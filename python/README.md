# Private Python and Ninja

Appleseed, OSPRay, and additional Qt modules normally use system Python 3.8
or newer. Appleseed and OSPRay also select Ninja for nested builds. Qt Base
and SVG alone do not require Python.

* Omit `ENABLE_PYTHON` and `ENABLE_NINJA` for automatic selection. Missing
  tools are built under `noinstall` when supported.
* `ENABLE_ALL=ON` (including the `everything` preset) prefers private tools.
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

On MSVC, invoking MSBuild directly avoids `find_python.bat`, NuGet,
and any bootstrap interpreter. A native
`_freeze_module` executable generates the required frozen standard-library
headers before `pythoncore` is compiled. The only separately built extension is
`unicodedata`; zlib and `binascii` are compiled into the core from bext's pinned
zlib-ng source.

IntelLLVM (`icx-cl`) and native x64 MinGW use the CMake project in `windows`.
It reads source lists and
frozen-module definitions from the pinned Windows projects, builds the native
freeze generator, and links a static interpreter with built-in `unicodedata`,
zlib, and `binascii`. The projects provide input metadata; MSBuild is not run.
The Intel build uses Intel's linker and stages its math runtime DLL so Python
can run outside the oneAPI environment. Intel's optional Visual Studio IDE
integration is not required. Build parallelism follows `BEXT_BUILD_JOBS`.

For MinGW the compatibility patch supplies declarations,
GCC constant-expression and intrinsic-header fixes, and the correct thread
backend and alignment. CPython's `DONT_USE_SEH` path handles memory maps because
GCC does not implement MSVC's structured exception syntax.

To exercise only the MinGW private-Python bootstrap, run from an MSYS2 UCRT64
shell with CMake, Ninja, GCC, G++, and Git available:

```sh
cmake -S . -B out/python-mingw -G Ninja \
  -DUSE_BRLCAD=OFF -DUSE_GDAL=OFF -DUSE_TCL=OFF \
  -DUSE_QT=ON -DENABLE_QT=OFF -DENABLE_PYTHON=ON
cmake --build out/python-mingw --target PYTHON_BLD-install --parallel 8
cmake -DPython3_EXECUTABLE="$PWD/out/python-mingw/noinstall/python/python.exe" \
  -P python/TestPythonIsolation.cmake
```

Windows staging also checks adjacent-script imports, subprocesses, threaded
compression, Unicode normalization, and compressed ZIPs.

Native x64 MSVC, IntelLLVM 2026.2.0, and MinGW are validated; MinGW was exercised
with MSYS2 UCRT64 and GCC 16.2.0. Win32 is unverified. ARM64 and cross compilation
need a native build-host stage and separate runtime validation.
