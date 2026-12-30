"""Exercise runtime dependency closure and package provenance with small PE fixtures."""

import importlib.util
import json
import os
from pathlib import Path
import struct
import subprocess
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location("windows_runtime", SOURCE / "CMake/BundleWindowsRuntime.py")
RUNTIME = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(RUNTIME)


def write_pe(path, imports=()):
    # One PE32+ section is enough for import-table parsing; it contains no code.
    pe_offset = 0x80
    optional_size = 0xF0
    raw_offset = 0x200
    section_size = 0x200
    section_address = 0x1000
    optional = pe_offset + RUNTIME.COFF_HEADER_SIZE
    data = bytearray(raw_offset + section_size)
    data[:2] = b"MZ"
    struct.pack_into("<I", data, RUNTIME.PE_POINTER_OFFSET, pe_offset)
    data[pe_offset:pe_offset + 4] = b"PE\0\0"
    struct.pack_into("<H", data, pe_offset + 6, 1)
    struct.pack_into("<H", data, pe_offset + 20, optional_size)
    struct.pack_into("<H", data, optional, 0x20B)
    descriptor_size = (len(imports) + 1) * RUNTIME.IMPORT_DESCRIPTOR_SIZE
    struct.pack_into("<II", data, optional + RUNTIME.PE_DIRECTORY_OFFSETS[0x20B] + 8,
                     section_address, descriptor_size)
    struct.pack_into("<IIII", data, optional + optional_size + 8,
                     section_size, section_address, section_size, raw_offset)
    name_offset = descriptor_size
    for index, name in enumerate(imports):
        struct.pack_into("<I", data, raw_offset + index * RUNTIME.IMPORT_DESCRIPTOR_SIZE + 12,
                         section_address + name_offset)
        encoded = name.encode("ascii") + b"\0"
        data[raw_offset + name_offset:raw_offset + name_offset + len(encoded)] = encoded
        name_offset += len(encoded)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)


class WindowsRuntimeTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="bext-runtime-")
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.prefix = self.root / "install"
        self.noinstall = self.root / "noinstall"
        self.compiler_bin = self.root / "msys/ucrt64/bin"
        self.compiler = self.compiler_bin / "g++.exe"
        self.dll = self.compiler_bin / "libfixture.dll"
        self.notice = self.root / "msys/ucrt64/share/licenses/fixture/LICENSE"
        self.notice.parent.mkdir(parents=True)
        self.notice.write_text("Fixture license evidence\n")
        self.database = self.root / "msys/var/lib/pacman/local/fixture-1.2.3-1"
        self.database.mkdir(parents=True)
        (self.database / "desc").write_text(
            "%NAME%\nfixture\n\n%VERSION%\n1.2.3-1\n\n%URL%\nhttps://example.invalid/fixture\n\n"
            "%LICENSE%\nspdx:MIT\n")
        (self.database / "files").write_text(
            "%FILES%\nucrt64/bin/libfixture.dll\nucrt64/share/licenses/fixture/LICENSE\n")
        write_pe(self.compiler)
        write_pe(self.dll, ("KERNEL32.dll",))
        write_pe(self.root / "windows/System32/KERNEL32.dll")
        write_pe(self.prefix / "bin/consumer.exe", ("libfixture.dll",))
        write_pe(self.noinstall / "python/python.exe", ("private.dll",))
        write_pe(self.noinstall / "python/private.dll", ("libfixture.dll",))
        self.noinstall_files = ["python/python.exe", "python/private.dll"]
        previous_system_root = os.environ.get("SystemRoot")
        def restore_environment():
            if previous_system_root is None:
                os.environ.pop("SystemRoot", None)
            else:
                os.environ["SystemRoot"] = previous_system_root
        self.addCleanup(restore_environment)
        os.environ["SystemRoot"] = str(self.root / "windows")
        self.config = {"installRoot": str(self.prefix), "noinstallRoot": str(self.noinstall),
                       "compiler": str(self.compiler), "binDir": "bin", "metadata": "",
                       "searchDirectories": [str(self.compiler_bin)],
                       "inventory": str(self.root / "runtime.json")}

    def bundle(self):
        RUNTIME.bundle(self.config, ["bin/consumer.exe"], self.noinstall_files)
        return RUNTIME.read_json(self.config["inventory"])

    def test_configuration_rejects_an_unselected_interpreter(self):
        script = self.root / "configure-runtime.cmake"
        script.write_text(
            'cmake_minimum_required(VERSION 3.26)\n'
            f'include("{(SOURCE / "CMake/BextWindowsRuntime.cmake").as_posix()}")\n'
            'set(WIN32 ON)\n'
            'set(Python3_EXECUTABLE "")\n'
            'bext_configure_windows_runtime()\n')
        result = subprocess.run(["cmake", "-P", str(script)], cwd=self.root,
                                text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn("requires a selected Python interpreter", " ".join(result.stdout.split()))

    def test_import_table_and_invalid_images(self):
        self.assertEqual(RUNTIME.pe_imports(self.prefix / "bin/consumer.exe"), ["libfixture.dll"])
        self.assertEqual(RUNTIME.pe_imports(self.compiler), [])
        for data in (b"", b"MZ", b"not a PE image"):
            with self.subTest(data=data):
                malformed = self.root / "malformed.dll"
                malformed.write_bytes(data)
                with self.assertRaises(ValueError):
                    RUNTIME.pe_imports(malformed)

    def test_invalid_import_addresses_fail(self):
        data = bytearray(self.dll.read_bytes())
        optional = 0x80 + RUNTIME.COFF_HEADER_SIZE
        struct.pack_into("<I", data, optional + RUNTIME.PE_DIRECTORY_OFFSETS[0x20B] + 8, 0x7FFFFFFF)
        self.dll.write_bytes(data)
        with self.assertRaisesRegex(ValueError, "Invalid PE import address"):
            RUNTIME.pe_imports(self.dll)

    def test_microsoft_runtime_variants_are_not_system_dependencies(self):
        catalog = RUNTIME.PackageCatalog(self.compiler)
        for name in ("msvcp140.dll", "msvcp140_1.dll", "msvcp140_atomic_wait.dll",
                     "msvcp140_codecvt_ids.dll", "VCRUNTIME140_1.dll", "concrt140.dll"):
            with self.subTest(name=name):
                self.assertTrue(catalog.is_compiler_runtime(name))

    def test_intel_openmp_has_distinct_package_and_license_evidence(self):
        sdk = self.root / "intel"
        documentation = sdk / "share/doc/compiler"
        documentation.mkdir(parents=True)
        (documentation / "credist.txt").write_text("/bin/libmmd.dll\n/bin/libiomp5md.dll\n")
        for name in ("licensing/c/LICENSE.rtf", "licensing/c/third-party-programs.txt",
                     "licensing/openmp/third-party-programs.txt"):
            notice = documentation / name
            notice.parent.mkdir(parents=True, exist_ok=True)
            notice.write_text(name + " evidence\n")
        compiler = sdk / "bin/icx-cl.exe"
        write_pe(compiler)
        catalog = RUNTIME.PackageCatalog(compiler)
        version_reader = RUNTIME.windows_file_version
        self.addCleanup(setattr, RUNTIME, "windows_file_version", version_reader)
        RUNTIME.windows_file_version = lambda path: "1.2.3.4"
        compiler_package = catalog.package(sdk / "bin/libmmd.dll")
        openmp_package = catalog.package(sdk / "bin/libiomp5md.dll")
        for field in ("component", "name", "purl", "license"):
            self.assertNotEqual(compiler_package[field], openmp_package[field])
        self.assertEqual(len(compiler_package["notices"]), 3)
        self.assertEqual(len(openmp_package["notices"]), 4)

    def test_closure_includes_private_tools_and_preserves_provenance(self):
        inventory = self.bundle()
        self.assertEqual((self.prefix / "bin/libfixture.dll").read_bytes(), self.dll.read_bytes())
        self.assertEqual(len(inventory["packages"]), 1)
        package = inventory["packages"][0]
        self.assertEqual(package["version"], "1.2.3-1")
        self.assertEqual(package["license"], "(MIT)")
        self.assertEqual(package["licenseText"], self.notice.read_text())
        self.assertTrue(all(len(item["sha256"]) == 64 for item in inventory["files"]))
        self.assertEqual({item["from"] for item in inventory["dependencies"]},
                         {"install/bin/consumer.exe", "noinstall/python/private.dll"})
        self.assertNotIn(str(self.root), json.dumps(inventory))

    def test_repeat_run_preserves_inventory_timestamp(self):
        expected = self.bundle()
        inventory = Path(self.config["inventory"])
        timestamp = inventory.stat().st_mtime_ns
        self.assertEqual(self.bundle(), expected)
        self.assertEqual(inventory.stat().st_mtime_ns, timestamp)

    def test_transitive_cycle_is_staged_once(self):
        other = self.compiler_bin / "other.dll"
        write_pe(self.dll, ("other.dll",))
        write_pe(other, ("libfixture.dll",))
        with (self.database / "files").open("a") as stream:
            stream.write("ucrt64/bin/other.dll\n")
        inventory = self.bundle()
        self.assertEqual(len(inventory["packages"]), 1)
        self.assertEqual(len(inventory["files"]), 3)
        self.assertTrue((self.prefix / "bin/other.dll").is_file())

    def test_partial_staging_is_recovered_after_missing_dependency(self):
        write_pe(self.dll, ("other.dll",))
        with self.assertRaisesRegex(ValueError, "Unresolved runtime DLL"):
            self.bundle()
        self.assertTrue((self.prefix / "bin/libfixture.dll").is_file())
        self.assertFalse(Path(self.config["inventory"]).exists())
        write_pe(self.compiler_bin / "other.dll")
        with (self.database / "files").open("a") as stream:
            stream.write("ucrt64/bin/other.dll\n")
        inventory = self.bundle()
        self.assertEqual(len(inventory["files"]), 3)
        self.assertIn("install/bin/consumer.exe", {item["from"] for item in inventory["dependencies"]})

    def test_unresolved_dependency_fails(self):
        self.dll.unlink()
        with self.assertRaisesRegex(ValueError, "Unresolved runtime DLL"):
            self.bundle()

    def test_untracked_private_binary_is_not_delivered(self):
        write_pe(self.noinstall / "bin/untracked.dll", ("missing.dll",))
        self.assertEqual(len(self.bundle()["packages"]), 1)

    def test_missing_license_evidence_fails(self):
        self.notice.unlink()
        with self.assertRaisesRegex(ValueError, "no license notices"):
            self.bundle()

    def use_sdk_metadata(self, dlls=("libfixture.dll",)):
        (self.database / "files").unlink()
        metadata = self.root / "sdk.json"
        RUNTIME.write_json(metadata, {"packages": [{"name": "SDK fixture", "version": "2.0",
            "url": "https://example.invalid/sdk", "purl": "pkg:generic/sdk@2.0",
            "license": "LicenseRef-SDK-fixture", "licenseFiles": [str(self.notice)],
            "dlls": list(dlls)}]})
        self.config["metadata"] = str(metadata)

    def test_microsoft_system_redist_needs_no_other_compiler(self):
        runtime = "msvcp140_atomic_wait.dll"
        self.use_sdk_metadata(("libfixture.dll", runtime))
        write_pe(self.root / "windows/System32" / runtime, ("KERNEL32.dll",))
        write_pe(self.prefix / "bin/consumer.exe", (runtime,))
        inventory = self.bundle()
        self.assertTrue((self.prefix / "bin" / runtime).is_file())
        self.assertIn("bin/" + runtime, {item["path"] for item in inventory["files"]})

    def test_selected_sdk_replaces_stale_microsoft_runtime_copy(self):
        runtime = "vcruntime140.dll"
        self.use_sdk_metadata(("libfixture.dll", runtime))
        selected = self.compiler_bin / runtime
        write_pe(selected, ("KERNEL32.dll",))
        (self.prefix / "bin" / runtime).write_bytes(selected.read_bytes() + b"stale copy")
        write_pe(self.prefix / "bin/consumer.exe", (runtime,))
        self.bundle()
        self.assertEqual((self.prefix / "bin" / runtime).read_bytes(), selected.read_bytes())

    def test_explicit_sdk_metadata_does_not_publish_local_paths(self):
        self.use_sdk_metadata()
        package = self.bundle()["packages"][0]
        self.assertEqual(package["version"], "2.0")
        self.assertNotIn("licenseFiles", package)
        self.assertNotIn(str(self.root), json.dumps(package))

    def test_adjacent_private_runtime_has_sdk_ownership(self):
        self.use_sdk_metadata()
        copied = self.noinstall / "python/libfixture.dll"
        copied.write_bytes(self.dll.read_bytes())
        self.noinstall_files.append("python/libfixture.dll")
        inventory = self.bundle()
        record = next(item for item in inventory["files"] if item["root"] == "noinstall")
        self.assertEqual(record["path"], "python/libfixture.dll")
        self.assertEqual(record["component"], inventory["packages"][0]["component"])

    def test_changed_private_runtime_copy_fails(self):
        self.use_sdk_metadata()
        copied = self.noinstall / "python/libfixture.dll"
        copied.write_bytes(self.dll.read_bytes() + b"changed copy")
        self.noinstall_files.append("python/libfixture.dll")
        with self.assertRaisesRegex(ValueError, "Private runtime differs"):
            self.bundle()

    def test_rtf_license_encoding_and_line_endings(self):
        notice = self.root / "license.rtf"
        notice.write_bytes(b"{\\rtf1\\ansi\\ansicpg1252 Copyright \xa9}\r\n")
        self.assertEqual(RUNTIME.read_notice(notice), "{\\rtf1\\ansi\\ansicpg1252 Copyright \u00a9}\n")


if __name__ == "__main__":
    unittest.main()
