"""Stage Windows runtime dependencies with package and license provenance."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys
from urllib.parse import quote


PE_POINTER_OFFSET = 0x3C
COFF_HEADER_SIZE = 24
SECTION_HEADER_SIZE = 40
IMPORT_DESCRIPTOR_SIZE = 20
PE_DIRECTORY_OFFSETS = {0x10B: 96, 0x20B: 112}
MSVC_RUNTIME = re.compile(r"(?:(?:msvcp|vcruntime)140(?:_[A-Za-z0-9_]+)?|concrt140|vcomp140)\.dll$", re.I)
GCC_RUNTIMES = {"libgcc_s_seh-1.dll", "libgcc_s_dw2-1.dll", "libstdc++-6.dll",
                "libwinpthread-1.dll", "libgomp-1.dll", "libatomic-1.dll"}
INTEL_RUNTIMES = {"libmmd.dll", "svml_dispmd.dll", "libiomp5md.dll", "libintlc.dll"}
PE_SUFFIXES = {".exe", ".dll", ".pyd"}


def read_json(path):
    return json.loads(Path(path).read_text(encoding="utf-8-sig"))


def write_json(path, value):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    contents = json.dumps(value, indent=2, sort_keys=True) + "\n"
    if path.exists() and path.read_text(encoding="utf-8") == contents:
        return
    temporary = path.with_suffix(path.suffix + ".tmp")
    with temporary.open("w", encoding="utf-8", newline="\n") as stream:
        stream.write(contents)
    temporary.replace(path)


def identifier(value):
    return re.sub(r"[^A-Za-z0-9.-]", "-", value)


def read_notice(path):
    data = path.read_bytes()
    try:
        return data.decode("utf-8-sig").replace("\r\n", "\n")
    except UnicodeDecodeError:
        codepage = re.search(rb"\\ansicpg([0-9]+)", data)
        if not data.startswith(b"{\\rtf") or not codepage:
            raise ValueError(f"License notice is not UTF-8 and has no declared RTF encoding: {path.name}")
        try:
            return data.decode("cp" + codepage[1].decode("ascii")).replace("\r\n", "\n")
        except (LookupError, UnicodeDecodeError) as error:
            raise ValueError(f"Cannot decode license notice {path.name}: {error}") from error


def windows_file_version(path):
    # The private bootstrap interpreter deliberately omits optional ctypes.
    # PowerShell already supplies the native Windows launcher environment.
    powershell = Path(os.environ["SystemRoot"]) / "System32/WindowsPowerShell/v1.0/powershell.exe"
    result = subprocess.run([str(powershell), "-NoProfile", "-NonInteractive",
        "-ExecutionPolicy", "Bypass", "-File", str(Path(__file__).with_name("WindowsFileVersion.ps1")),
        str(path)], text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if result.returncode:
        raise ValueError(f"Cannot read runtime version for {path.name}: {result.stderr.strip()}")
    return result.stdout.strip()


def pe_imports(path):
    """Read import names without loading code or invoking another toolchain."""
    data = Path(path).read_bytes()

    def unpack(fmt, offset):
        if offset < 0 or offset + struct.calcsize(fmt) > len(data):
            raise ValueError(f"Truncated PE image: {path}")
        return struct.unpack_from(fmt, data, offset)

    if data[:2] != b"MZ":
        raise ValueError(f"Not a PE image: {path}")
    pe, = unpack("<I", PE_POINTER_OFFSET)
    if data[pe:pe + 4] != b"PE\0\0":
        raise ValueError(f"Invalid PE signature: {path}")
    sections, = unpack("<H", pe + 6)
    optional_size, = unpack("<H", pe + 20)
    optional = pe + COFF_HEADER_SIZE
    magic, = unpack("<H", optional)
    if magic not in PE_DIRECTORY_OFFSETS:
        raise ValueError(f"Unsupported PE optional header: {path}")
    directory = optional + PE_DIRECTORY_OFFSETS[magic]
    import_rva, import_size = unpack("<II", directory + 8)
    if not import_rva:
        return []
    mappings = []
    for index in range(sections):
        section = optional + optional_size + index * SECTION_HEADER_SIZE
        virtual_size, address, raw_size, raw = unpack("<IIII", section + 8)
        mappings.append((address, virtual_size, raw_size, raw))

    def offset(rva, size):
        for address, virtual_size, raw_size, raw in mappings:
            delta = rva - address
            if 0 <= delta < max(virtual_size, raw_size):
                if delta + size > raw_size or raw + delta + size > len(data):
                    break
                return raw + delta
        raise ValueError(f"Invalid PE import address in {path}: {rva:#x}")

    names = []
    for delta in range(0, import_size, IMPORT_DESCRIPTOR_SIZE):
        descriptor = offset(import_rva + delta, IMPORT_DESCRIPTOR_SIZE)
        fields = unpack("<IIIII", descriptor)
        if not any(fields):
            return sorted(set(names), key=str.casefold)
        start = offset(fields[3], 1)
        end = data.find(b"\0", start)
        if end < 0:
            raise ValueError(f"Unterminated PE import name: {path}")
        name = data[start:end].decode("ascii")
        if Path(name).name != name or "/" in name or "\\" in name:
            raise ValueError(f"Invalid PE import name in {path}: {name}")
        names.append(name)
    raise ValueError(f"Unterminated PE import directory: {path}")


def pacman_fields(path):
    fields = {}
    field = None
    for line in path.read_text(encoding="utf-8").splitlines():
        if line.startswith("%") and line.endswith("%"):
            field = line.strip("%")
            fields[field] = []
        elif line and field:
            fields[field].append(line)
    return fields


class PackageCatalog:
    def __init__(self, compiler, metadata=None):
        self.compiler = Path(compiler).resolve()
        self.prefix = self.compiler.parent.parent
        self.msys = self.prefix.parent
        self.files = {}
        self.packages = {}
        self.intel_root = None
        self.intel_redistributables = set()
        if self.compiler.stem.casefold() in ("icx-cl", "icx", "icpx"):
            for root in self.compiler.parents:
                redist = root / "share/doc/compiler/credist.txt"
                if redist.is_file():
                    self.intel_root = root
                    self.intel_redistributables = {name.casefold() for name in
                        re.findall(r"(?i)/bin/([A-Za-z0-9_.+-]+[.]dll)", redist.read_text())}
                    break
        database = self.msys / "var/lib/pacman/local"
        if database.is_dir():
            for directory in sorted(database.iterdir()):
                if not (directory / "files").is_file():
                    continue
                description = pacman_fields(directory / "desc")
                for name in pacman_fields(directory / "files").get("FILES", []):
                    path = self.msys / name
                    if path.suffix.lower() == ".dll":
                        self.files[os.path.normcase(str(path.resolve()))] = (directory, description)
        if metadata:
            for package in read_json(metadata)["packages"]:
                for name in package["dlls"]:
                    self.packages[name.casefold()] = package

    def is_compiler_runtime(self, name):
        key = name.casefold()
        return (key in GCC_RUNTIMES or key in INTEL_RUNTIMES or
                key in self.intel_redistributables or key in self.packages or
                MSVC_RUNTIME.fullmatch(name))

    def package(self, path):
        path = Path(path).resolve()
        supplied = self.packages.get(path.name.casefold())
        if supplied:
            return self.supplied_package(supplied)
        if self.intel_root and path.name.casefold() in self.intel_redistributables:
            version = windows_file_version(path)
            openmp = path.name.casefold() == "libiomp5md.dll"
            family = "openmp" if openmp else "compiler"
            display_family = "OpenMP" if openmp else "compiler"
            documentation = self.intel_root / "share/doc/compiler"
            notices = [documentation / name for name in ("credist.txt", "licensing/c/LICENSE.rtf",
                       "licensing/c/third-party-programs.txt")]
            if openmp:
                notices.append(documentation / "licensing/openmp/third-party-programs.txt")
            if not all(notice.is_file() for notice in notices):
                raise ValueError("Intel compiler runtime license evidence is incomplete")
            return {
                "component": "runtime-intel-" + family + "-" + version,
                "name": "Intel " + display_family + " runtime", "version": version,
                "url": "https://www.intel.com/content/www/us/en/developer/tools/oneapi/dpc-compiler.html",
                "purl": "pkg:generic/intel/" + family + "-runtime@" + version,
                "license": "LicenseRef-Intel-" + ("OpenMP" if openmp else "Compiler") + "-Runtime",
                "licenseName": "Intel compiler SDK license and redistribution notices",
                "licenseDeclaration": "Original license and redistributable list supplied with the selected Intel SDK",
                "notices": notices,
                "sourceInfo": "Compiler SDK redistributable; version read from the runtime PE version resource",
            }
        if MSVC_RUNTIME.fullmatch(path.name):
            version = windows_file_version(path)
            notices = [Path(__file__).parent / "licenses/msvc-runtime.txt"]
            candidates = list(path.parents) + list(self.compiler.parents)
            if os.environ.get("VSINSTALLDIR"):
                candidates.insert(0, Path(os.environ["VSINSTALLDIR"]))
            for candidate in candidates:
                notice = candidate / "Licenses/1033/Redist.txt"
                if notice.is_file():
                    notices.append(notice)
                    break
            return {
                "component": "runtime-msvc-" + version,
                "name": "Microsoft Visual C++ runtime", "version": version,
                "url": "https://learn.microsoft.com/cpp/windows/redistributing-visual-cpp-files",
                "purl": "pkg:generic/microsoft/visual-cpp-runtime@" + version,
                "license": "NOASSERTION", "licenseName": "Microsoft runtime terms by reference",
                "licenseDeclaration": "Microsoft runtime terms: https://aka.ms/VCRedistLicense; "
                    "the bundled redistribution notice does not replace those terms",
                "notices": notices,
                "sourceInfo": "SDK redistributable; version read from the runtime PE version resource",
            }
        record = self.files.get(os.path.normcase(str(path)))
        if not record:
            raise ValueError(f"No package/license metadata for runtime {path.name}; "
                             "set BEXT_WINDOWS_RUNTIME_METADATA to its package metadata")
        directory, fields = record
        name = fields["NAME"][0]
        version = fields["VERSION"][0]
        component = "runtime-" + identifier(name)
        files = pacman_fields(directory / "files").get("FILES", [])
        notices = [self.msys / item for item in files
                   if ("/share/licenses/" in "/" + item or
                       re.fullmatch(r"(?:COPYING|COPYRIGHT|LICEN[CS]E)(?:[.].*)?", Path(item).name, re.I))
                   and (self.msys / item).is_file()]
        if not notices:
            raise ValueError(f"Installed runtime package {name} has no license notices")
        declarations = fields.get("LICENSE", [])
        if declarations and all(value.startswith("spdx:") for value in declarations):
            license_id = " AND ".join("(" + value[len("spdx:"):] + ")"
                                      for value in declarations)
        else:
            license_id = "LicenseRef-" + component
        return {
            "component": component, "name": name, "version": version,
            "url": fields.get("URL", ["NOASSERTION"])[0],
            "purl": "pkg:generic/msys2/" + quote(name, safe="") + "@" + quote(version, safe=""),
            "license": license_id, "licenseName": name + " installed package license",
            "licenseDeclaration": "; ".join(declarations),
            "notices": notices,
            "sourceInfo": f"Installed MSYS2 binary package {name} {version}",
        }

    @staticmethod
    def supplied_package(package):
        required = {"name", "version", "url", "purl", "license", "licenseFiles"}
        missing = required - package.keys()
        if missing:
            raise ValueError(f"Runtime metadata lacks fields: {sorted(missing)}")
        component = "runtime-" + identifier(package["name"])
        notices = [Path(path) for path in package["licenseFiles"]]
        if not notices or not all(path.is_file() for path in notices):
            raise ValueError(f"Runtime {package['name']} license evidence is unavailable")
        public = {key: package[key] for key in required - {"licenseFiles"}}
        return {**public, "component": component, "notices": notices,
                "licenseName": package.get("licenseName", package["name"]),
                "licenseDeclaration": package["license"],
                "sourceInfo": package.get("sourceInfo", "Redistributable SDK runtime " + package["name"])}


def copy_if_different(source, destination):
    destination.parent.mkdir(parents=True, exist_ok=True)
    if source.resolve() == destination.resolve():
        return
    if not destination.exists() or source.read_bytes() != destination.read_bytes():
        shutil.copy2(source, destination)


def bundle(config, installed_files, noinstall_files=()):
    prefix = Path(config["installRoot"]).resolve()
    noinstall = Path(config["noinstallRoot"]).resolve()
    binary = prefix / config["binDir"]
    system = Path(os.environ["SystemRoot"]) / "System32"
    catalog = PackageCatalog(config["compiler"], config.get("metadata"))
    directories = [Path(path) for path in config["searchDirectories"] if path]
    previous = read_json(config["inventory"]) if Path(config["inventory"]).exists() else {}
    previous_files = {Path(item["path"]).name.casefold() for item in previous.get("files", [])
                      if item.get("root", "install") == "install" and item["path"].lower().endswith(".dll")}
    providers = {}
    installed_dlls = {path.name.casefold(): path for path in binary.glob("*.dll")}
    files = {}
    dependencies = set()
    pending = []
    seen = set()
    package_cache = {}
    source_files = {os.path.normcase(str((prefix / relative).resolve())) for relative in installed_files
                    if Path(relative).suffix.lower() in PE_SUFFIXES}
    source_files.update(os.path.normcase(str((noinstall / relative).resolve())) for relative in noinstall_files
                        if Path(relative).suffix.lower() in PE_SUFFIXES)

    def is_source(path):
        return os.path.normcase(str(path.resolve())) in source_files

    def label(path):
        for root, name in ((prefix, "install"), (noinstall, "noinstall")):
            try:
                return name + "/" + path.relative_to(root).as_posix()
            except ValueError:
                pass
        raise ValueError(f"Runtime dependency is outside the configured outputs: {path.name}")

    def stage(path):
        path = path.resolve()
        key = path.name.casefold()
        if key in providers:
            return providers[key]
        package = catalog.package(path)
        component = package["component"]
        if component not in package_cache:
            notices = []
            for index, notice in enumerate(package.pop("notices")):
                relative = f"share/doc/legal/runtime/{component}/{index}-{notice.name}"
                copy_if_different(notice, prefix / relative)
                contents = read_notice(notice)
                notices.append(contents)
                files["install/" + relative] = {"root": "install", "path": relative, "component": component,
                                   "sha256": hashlib.sha256((prefix / relative).read_bytes()).hexdigest()}
            package["licenseText"] = "\n\n".join(notices)
            package_cache[component] = package
        destination = installed_dlls.get(key, binary / path.name)
        installed_dlls[key] = destination
        relative = destination.relative_to(prefix).as_posix()
        copy_if_different(path, prefix / relative)
        files["install/" + relative] = {"root": "install", "path": relative, "component": component,
                           "sha256": hashlib.sha256((prefix / relative).read_bytes()).hexdigest()}
        providers[key] = component
        pending.append((path, "install/" + relative))
        return component

    def resolve(name, origin=None):
        if name.casefold() in providers:
            return installed_dlls[name.casefold()], providers[name.casefold()]
        compiler_runtime = catalog.is_compiler_runtime(name)
        if origin and (origin / name).is_file() and is_source(origin / name) and not compiler_runtime:
            local = (origin / name).resolve()
            if local.name.casefold() not in previous_files:
                return local, None
        own = installed_dlls.get(name.casefold(), binary / name)
        if own.is_file() and is_source(own) and name.casefold() not in previous_files:
            if not compiler_runtime:
                return own, None
        if name.lower().startswith(("api-ms-", "ext-ms-")):
            return None, None
        if (system / name).is_file() and not own.is_file() and not compiler_runtime:
            return None, None
        for directory in directories:
            candidate = directory / name
            if candidate.is_file():
                return candidate, stage(candidate)
        if own.is_file():
            return own, stage(own)
        # Intel can use the installed Microsoft redistributable without a
        # Visual Studio compiler installation. Copy it rather than treating
        # the machine's runtime as an implicit deployment prerequisite.
        if MSVC_RUNTIME.fullmatch(name) and (system / name).is_file():
            return system / name, stage(system / name)
        raise ValueError(f"Unresolved runtime DLL: {name}")

    for relative in installed_files:
        path = prefix / relative
        if path.suffix.lower() in PE_SUFFIXES:
            pending.append((path, "install/" + relative))
            if catalog.is_compiler_runtime(path.name):
                resolve(path.name)
    for relative in noinstall_files:
        path = noinstall / relative
        if path.is_file() and path.suffix.lower() in PE_SUFFIXES:
            pending.append((path, "noinstall/" + path.relative_to(noinstall).as_posix()))
            if catalog.is_compiler_runtime(path.name):
                runtime, component = resolve(path.name)
                source_hash = hashlib.sha256(path.read_bytes()).hexdigest()
                if source_hash != hashlib.sha256(runtime.read_bytes()).hexdigest():
                    raise ValueError(f"Private runtime differs from the selected SDK; reinstall its tool: {relative}")
                files["noinstall/" + relative] = {"root": "noinstall", "path": relative,
                    "component": component, "sha256": source_hash}
    while pending:
        path, relative = pending.pop()
        key = (str(path.resolve()).casefold(), relative)
        if key in seen:
            continue
        seen.add(key)
        for name in pe_imports(path):
            dependency, component = resolve(name, path.parent)
            if component:
                dependencies.add((relative, component))
            elif dependency:
                pending.append((dependency, label(dependency)))
    previous_owners = {(item["from"], item["component"]): item["owner"]
                       for item in previous.get("dependencies", []) if "owner" in item}
    dependency_records = []
    for source, component in sorted(dependencies):
        record = {"from": source, "component": component}
        if (source, component) in previous_owners:
            record["owner"] = previous_owners[source, component]
        dependency_records.append(record)
    result = {"schemaVersion": 1, "packages": sorted(package_cache.values(), key=lambda item: item["component"]),
              "files": sorted(files.values(), key=lambda item: (item["root"], item["path"])),
              "dependencies": dependency_records}
    write_json(config["inventory"], result)
    print(f"Staged {len(files)} runtime files from {len(package_cache)} packages")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--config")
    parser.add_argument("--files")
    parser.add_argument("--noinstall-files")
    parser.add_argument("--inventory")
    parser.add_argument("--ownership")
    args = parser.parse_args()
    try:
        if args.inventory and args.ownership:
            inventory = read_json(args.inventory)
            owners = {item["path"]: item["component"] for item in read_json(args.ownership)["files"]}
            for dependency in inventory["dependencies"]:
                dependency["owner"] = owners.get(dependency["from"], "")
            write_json(args.inventory, inventory)
            return
        if not args.config or not args.files:
            parser.error("supply --config and --files, or --inventory and --ownership")
        config = read_json(args.config)
        files = Path(args.files).read_text(encoding="utf-8").splitlines()
        noinstall_files = (Path(args.noinstall_files).read_text(encoding="utf-8").splitlines()
                           if args.noinstall_files else [])
        bundle(config, files, noinstall_files)
    except (OSError, ValueError, KeyError, struct.error) as error:
        parser.exit(1, f"Windows runtime packaging failed: {error}\n")


if __name__ == "__main__":
    main()
