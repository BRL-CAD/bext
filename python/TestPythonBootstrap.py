"""Exercise the private interpreter as a dependency build tool."""

import binascii
from concurrent.futures import ThreadPoolExecutor
import json
import math
import os
from pathlib import Path
import subprocess
import sys
import sysconfig
import tempfile
import unicodedata
import zipfile
import zlib


def main():
    payload = "private interpreter \N{SNOWMAN}".encode()
    assert zlib.decompress(zlib.compress(payload)) == payload
    assert binascii.unhexlify(binascii.hexlify(payload)) == payload
    assert unicodedata.normalize("NFC", "e\u0301") == "\u00e9"
    assert math.isnan(float("nan"))
    assert math.isinf(float("inf"))
    assert math.copysign(1.0, -0.0) == -1.0
    integer_limit = sys.maxsize
    assert -(-integer_limit - 1) == integer_limit + 1
    assert list(range(integer_limit - 1, integer_limit + 2)) == [
        integer_limit - 1, integer_limit, integer_limit + 1
    ]
    assert sysconfig.get_platform()
    if sys.platform == "win32":
        assert sys.winver == f"{sys.version_info.major}.{sys.version_info.minor}"

    # Larger inputs release the GIL, exercising the configured thread backend.
    inputs = [payload, payload * zlib.DEF_BUF_SIZE]
    with ThreadPoolExecutor(max_workers=len(inputs)) as executor:
        compressed = executor.map(zlib.compress, inputs)
        assert list(executor.map(zlib.decompress, compressed)) == inputs

    with tempfile.TemporaryDirectory(prefix="python-bootstrap-") as temporary:
        root = Path(temporary)
        poison = root / "poison"
        poison.mkdir()
        (poison / "sitecustomize.py").write_text(
            "raise RuntimeError('imported external sitecustomize')\n", encoding="utf-8"
        )
        helper = root / "helper.py"
        helper.write_text("value = 42\n", encoding="utf-8")
        script = root / "build.py"
        script.write_text(
            "import helper, json, pathlib, site, sys\n"
            "assert helper.value == 42\n"
            "assert sys.flags.ignore_environment and sys.flags.no_user_site\n"
            "assert not site.ENABLE_USER_SITE\n"
            "print(json.dumps(sys.path))\n",
            encoding="utf-8",
        )
        environment = dict(os.environ, PYTHONHOME=str(poison), PYTHONPATH=str(poison),
                           PYTHONUSERBASE=str(poison))
        result = subprocess.run(
            [sys.executable, str(script)], cwd=poison, env=environment,
            check=True, capture_output=True, text=True,
        )
        search_path = [Path(entry).resolve() for entry in json.loads(result.stdout)]
        assert search_path[0] == root.resolve()
        runtime = Path(sys.prefix).resolve()
        assert all(entry.is_relative_to(runtime) for entry in search_path[1:])

        archive = root / "modules.zip"
        with zipfile.ZipFile(archive, "w", compression=zipfile.ZIP_DEFLATED) as output:
            output.writestr("helper.py", helper.read_bytes())
        with zipfile.ZipFile(archive) as source:
            assert source.read("helper.py") == helper.read_bytes()

    print("Private Python bootstrap checks passed")


if __name__ == "__main__":
    main()
