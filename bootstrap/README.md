# Tool bootstrap

## Version policy

Bootstrap tool releases are selected as a jointly vetted set. Validation
should begin with the latest stable CMake, CPython, and Ninja releases. An
older release should be retained only for a documented compatibility problem;
the bootstrap must remain functional rather than advancing a version solely
because it is available. The complete set must pass the supported host and
dependency-toolchain acceptance builds before its pins are updated for
production use.

The launchers build the pinned CMake release described by `CMakeSource.txt`
from a shallow Git checkout whose revision is verified before use. The source,
build, and install trees live under the ignored `out/bootstrap-tools`
directory. The launchers forward their arguments to the private executable
and never modify the caller's `PATH`.

Use Git and a C++ toolchain. On Linux install make and OpenSSL development
headers. On macOS install the Xcode command line tools. On Windows use an x64
Visual Studio developer shell, or use the MSYS2 UCRT64 tools listed in
[INSTALL.md](../INSTALL.md). Keep source and build paths free of spaces for
the Unix configure scripts.

Windows examples:

```powershell
./bext-cmake.ps1 --preset everything
./bext-cmake.ps1 --build build/everything/Release --config Release --parallel 8
```

POSIX and MSYS/MinGW examples:

```sh
./bext-cmake.sh --preset everything
./bext-cmake.sh --build build/everything/Release --config Release --parallel 8
```

Set `BEXT_BOOTSTRAP_OFFLINE=ON` to prevent the launcher fetching CMake.
It reuses a completed runtime for the pinned revision, or rebuilds from
the matching local Git checkout. Rerun the same command after an interrupted
installation. The launcher records the revision only after staging finishes.
This setting applies only to CMake. Prepopulate the project's submodules
separately for an offline build. `BEXT_BOOTSTRAP_JOBS` controls POSIX
bootstrap parallelism.

## Native MSVC bootstrap

Upstream CMake's `bootstrap` script supports Unix, macOS, MSYS, and MinGW, but
not native MSVC. `BootstrapCMakeMSVC.ps1` supplies that missing first stage. It:

1. Locates the MSVC command-line tools with Visual Studio Installer's
   `vswhere.exe`. Visual Studio's optional CMake component is not used.
2. Generates the same reduced headers and source groups as upstream
   `bootstrap`.
3. Compiles the reduced CMake directly with `cl.exe` response files.
4. Adds an NMake-only bootstrap generator to a generated copy of `cmake.cxx`.
5. Uses that executable to configure CMake's full source tree, then builds the
   `cmake`, `ctest`, `cpack`, and `cmcldeps` targets with NMake.
6. Stages those executables, `Modules`, and `Templates` as the private runtime.
   `cmcldeps.exe` is required when private CMake generates Ninja builds for
   MSVC sources that use the Windows resource compiler.

The native first stage derives its source lists from upstream's own `bootstrap`
file. Only the NMake generator source, three small NMake hooks, and one Windows
SDK compatibility substitution are maintained locally and must be reviewed
when changing the pinned CMake version.

The current prototype targets a native x64 host and MSVC toolchain. Supporting
native ARM64 or x86 requires parameterizing the Visual Studio architecture and
validating the corresponding SDK libraries; it does not require a different
bootstrap design.

## Validation

Run `python3 CMake/tests/test_bootstrap.py` for the offline launcher and tool
selection tests. The manual **Source bootstrap** workflow builds pinned CMake
on Linux, macOS, and Windows, configures `everything`, then uses the cached
launcher to build Python, Ninja, libpng, and Tcl. A separate MinGW job
builds Ninja with system Python. Use **Full dependency stacks** for the
complete dependency builds.

To check zlib-ng after staging the libraries, run these commands from the
repository root. Adjust `ZLIB_ROOT` for a custom install prefix.

```sh
cmake -S zlib-ng/tests -B build/zlib-consumer -DZLIB_ROOT="$PWD/build/everything/Release/install"
cmake --build build/zlib-consumer --config Release
ctest --test-dir build/zlib-consumer -C Release --output-on-failure
```
