# Private Python bootstrap prototype

This package can build CPython from pinned source and stage it under
`noinstall`. The private build never installs into or imports from a system
Python installation.

Appleseed and OSPRay configurations first look for a suitable system Python.
Set `ENABLE_PYTHON=ON` to force the private build. If no system interpreter is
available, the private build is selected automatically; setting
`ENABLE_PYTHON=OFF` makes a missing system interpreter a configuration error.
The reduced Qt Base and Qt SVG build disables its Python-backed SBOM tooling
and does not require Python. Setting `QT_ADDITIONAL_MODULES` enables the same
system-or-private Python selection because optional Qt modules may use Python
during their builds.

On Windows, the build uses MSBuild directly rather than CPython's `build.bat`.
That avoids `find_python.bat`, NuGet, and any bootstrap interpreter. A native
`_freeze_module` executable generates the required frozen standard-library
headers before `pythoncore` is compiled. The only separately built extension is
`unicodedata`; zlib and `binascii` are compiled into the core from bext's pinned
zlib source.

The launcher uses CPython's isolated configuration defaults, which ignore
Python environment variables and user site packages. It deliberately retains
the invoked script directory so dependency build scripts can import adjacent
helpers. `StagePython.cmake` verifies the staged runtime before installation is
considered complete.

The Windows x64 MSVC path is validated. Win32 follows the same project layout
but is not yet exercised. Windows ARM64 needs a native build-host stage for the
freeze generator. The POSIX configure/make path is present but still needs
Linux and macOS validation. A pure-MinGW source bootstrap is not yet
implemented; it is tracked as follow-up work because upstream CPython's native
Windows build is MSVC-oriented. The separate CMake launcher can configure and
build this package without either tool being installed on `PATH`.
