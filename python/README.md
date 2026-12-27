# Private Python and Ninja

Appleseed, OSPRay, and additional Qt modules normally use system Python 3.8
or newer. Appleseed and OSPRay also select Ninja for nested builds. Qt Base
and SVG alone do not require Python.

* Omit `ENABLE_PYTHON` and `ENABLE_NINJA` for automatic selection. Missing
  tools are built under `noinstall` when supported.
* `ENABLE_ALL=ON` (including the `everything` preset) prefers private tools.
  MinGW always requires system Python.
* Set the corresponding option to `ON` to request the private tool or
  `OFF` to require the system tool. Use `Python3_EXECUTABLE` and
  `NINJA_EXECUTABLE` to specify system executable paths. Private builds
  leave these cache entries untouched.
* For build directories created with the earlier prototype, clear the old
  cached choices with `-UENABLE_PYTHON -UENABLE_NINJA -UPython3_EXECUTABLE
  -UNINJA_EXECUTABLE` once before reconfiguring.

The private interpreter ignores Python environment variables and user site
packages. Scripts retain their own directory on the import path so they can
load adjacent helpers. Both platforms run `TestPythonIsolation.cmake` during
installation with deliberately invalid Python environment settings and
verify zlib-ng compression and CRC support.

On POSIX, configure and make build the patched CPython sources. Both
`binascii` and `zlib` link to bext's prefixed static zlib-ng archive.

On Windows, invoking MSBuild directly avoids `find_python.bat`, NuGet,
and any bootstrap interpreter. A native
`_freeze_module` executable generates the required frozen standard-library
headers before `pythoncore` is compiled. The only separately built extension is
`unicodedata`; zlib and `binascii` are compiled into the core from bext's pinned
zlib-ng source.

The native Windows bootstrap targets x64 MSVC. Win32 is unverified.
ARM64 needs a native build-host stage for the freeze generator. Building
CPython with MinGW is tracked in [TODO](../TODO).
