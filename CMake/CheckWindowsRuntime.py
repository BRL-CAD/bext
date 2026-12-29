"""Load every delivered Windows DLL without using compiler directories on PATH."""

import argparse
import os
from pathlib import Path
import subprocess

from BundleWindowsRuntime import read_json


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--manifest", required=True)
    parser.add_argument("--root", required=True)
    parser.add_argument("--load-tester", required=True)
    parser.add_argument("--bin-dir", default="bin")
    args = parser.parse_args()
    manifest = read_json(args.manifest)
    if manifest["install_root"] != ".":
        parser.error("the combined package manifest is required")
    root = Path(args.root).resolve()
    load_tester = Path(args.load_tester).resolve()
    if not load_tester.is_file():
        parser.error("the native DLL load tester is missing")
    system = Path(os.environ["SystemRoot"])
    runtime_bin = root / "install" / args.bin_dir
    failures = []
    count = 0
    for item in manifest["files"]:
        path = (root / item["path"]).resolve()
        if root not in path.parents:
            parser.error("package path escapes the output root")
        if path.suffix.lower() not in (".dll", ".pyd"):
            continue
        environment = {key: value for key, value in os.environ.items() if key.casefold() != "path"}
        environment["PATH"] = os.pathsep.join(str(directory) for directory in
            (path.parent, runtime_bin, system / "System32", system))
        result = subprocess.run([str(load_tester), str(path)], cwd=path.parent, env=environment,
                                text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        count += 1
        if result.returncode:
            failures.append(item["path"])
            print(result.stdout.strip())
    print(f"Checked {count} delivered DLLs; failures: {len(failures)}")
    if failures:
        parser.exit(1, "Isolated DLL loading failed: " + ", ".join(failures) + "\n")


if __name__ == "__main__":
    main()
