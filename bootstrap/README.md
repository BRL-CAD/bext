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
and preserve the caller's `PATH`. The Intel launcher exposes its private Ninja
only while running its child CMake process.

Use Git and a C++ toolchain. On Linux install make and OpenSSL development
headers. On macOS install the Xcode command line tools. On Windows use an x64
Visual Studio developer shell for MSVC, an initialized oneAPI compiler shell
for IntelLLVM, or the MSYS2 UCRT64 tools listed in
[INSTALL.md](../INSTALL.md). Keep source and build paths free of spaces for
the Unix configure scripts.

Windows examples:

```powershell
./bext-cmake.ps1 --preset everything
./bext-cmake.ps1 --build build/everything/Release --config Release --parallel 8

./bext-cmake.ps1 --preset everything -B build/intel -DCMAKE_C_COMPILER=icx-cl -DCMAKE_CXX_COMPILER=icx-cl
./bext-cmake.ps1 --build build/intel --config Release --parallel 8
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
The Intel first stage also requires the pinned `ninja/ninja` submodule and
honors offline mode when populating it. Prepopulate the project's other
submodules separately for an offline build. `BEXT_BOOTSTRAP_JOBS` controls
bootstrap parallelism.

The CMake bootstrap builds its C/C++ command-line tools and disables discovery
of the Fortran and Swift compilers used only by CMake's own test suite.

## Native Windows bootstrap

Upstream CMake's `bootstrap` script supports Unix, macOS, MSYS, and MinGW, but
not native MSVC-compatible drivers. `BootstrapCMakeWindows.ps1` supplies that
missing first stage. For MSVC it:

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

For IntelLLVM it first compiles Ninja directly with `icx-cl`, using source
groups and generated lexers from the pinned Ninja project. No Python, CMake,
MSBuild, or NMake is needed for that step. It then compiles the reduced CMake
with Intel and links it with Intel's `lld-link`. The first-stage CMake uses
Ninja to build the full CMake tools with the same Intel compiler and linker.
The private runtime includes Ninja and Intel's required math runtime DLL.

The native launcher selects the host compiler from explicit CMake compiler
arguments, an existing build directory's cache, or `CXX`/`CC`, in that order.
It defaults to MSVC when none is specified. Set `BEXT_BOOTSTRAP_COMPILER` to
`MSVC` or `IntelLLVM` to select it explicitly; a conflicting compiler request
is an error. Each compiler has separate build and installation directories.
Intel configure commands default to Ninja and `icx-cl` when not specified.
In MSYS2 UCRT64, `bext-cmake.sh` bootstraps CMake with MinGW using upstream's
bootstrap script. None of these host bootstraps substitutes another stack's
compiler.

Intel's Windows compiler requires Microsoft's C++ standard-library headers and
libraries, CRT startup/runtime development files, and Windows SDK. Install the
standalone Microsoft C++ Build Tools with its C++ toolset and Windows SDK;
the Visual Studio IDE is optional. The SDK alone supplies the UCRT and Windows
platform files, but not all of the C++ and CRT development files Intel needs.
Initialize the C++ tools and oneAPI environment before running the launcher.
The Intel host bootstrap uses Intel's compiler and LLVM tools without invoking
the MSVC compiler or MSBuild.

The Intel dependency recipes also select the bundled LLVM linker explicitly:
the driver can discover Visual Studio's linker by absolute path even when it
is absent from `PATH`. The launcher and nested CMake builds load
`CMake/WindowsIntelLLVM.cmake` before `project()` so compiler identification
and direct linker/librarian discovery also select Intel's LLVM tools.
Reconfiguration reapplies that selection after loading saved compiler information.
Qt installs a dedicated `win32-icx` qmake specification that selects Intel and
LLVM tools without probing `cl.exe`.

Most dependencies use Ninja, but the Tcl-family Windows recipes require NMake
syntax. Both MSVC and Intel use NMake from the required C++ Build Tools.
Intel recipes explicitly select `icx-cl`, `lld-link`, and `llvm-lib`, including
the tools used by their configuration probes. MinGW uses GNU make.
When LLVM is enabled, its optimized Windows assembly objects also use the
`ml64.exe` MASM assembler supplied by the Microsoft C++ toolset. The Windows
SDK supplies the resource compiler (`rc.exe`) and manifest tool (`mt.exe`).

These prerequisites are documented by
[Intel's command-line environment guide](https://www.intel.com/content/www/us/en/docs/oneapi/programming-guide/2025-1/use-the-setvars-script-with-windows.html)
and Microsoft's guides to the
[standalone C++ Build Tools](https://learn.microsoft.com/en-us/cpp/build/building-on-the-command-line)
and [CRT development files](https://learn.microsoft.com/en-us/cpp/porting/upgrade-your-code-to-the-universal-crt).

The native first stage derives its source lists from upstream's own `bootstrap`
file. Only the NMake generator source, three small NMake hooks, and one Windows
SDK compatibility substitution are maintained locally and must be reviewed
when changing the pinned CMake version.

The native bootstrap targets x64 MSVC and IntelLLVM hosts. Supporting
native ARM64 or x86 requires parameterizing the Visual Studio architecture and
validating the corresponding SDK libraries; it does not require a different
bootstrap design.

## Validation

Run `python3 CMake/tests/test_bootstrap.py` for the offline launcher and tool
selection tests. The manual **Source bootstrap** workflow builds pinned CMake
on Linux, macOS, and Windows, configures `everything`, then uses the cached
launcher to build Python, Ninja, libpng, and Tcl. A separate MinGW job
bootstraps Python and Ninja from source. Use **Full dependency stacks** for the
complete dependency builds.
The Windows bootstrap job also checks that recursive NMake recipes retain
their selected compiler, linker, and librarian.

After an `everything` build on Windows, run the staged `tclsh` with
`tcl/tests/test_stack.tcl` to exercise the Tcl, Tk, Itcl, Thread, Itk, and
Tktable packages. Configure `ispc/tests` with `ISPC_EXECUTABLE` pointing to
the staged compiler, build it, and run CTest to check the Windows x64
large-stack ABI, including MinGW's stack-probe symbol and guard-page growth.

To check zlib-ng after staging the libraries, run these commands from the
repository root. Adjust `ZLIB_ROOT` for a custom install prefix.

```sh
cmake -S zlib-ng/tests -B build/zlib-consumer -DZLIB_ROOT="$PWD/build/everything/Release/install"
cmake --build build/zlib-consumer --config Release
ctest --test-dir build/zlib-consumer -C Release --output-on-failure
```
