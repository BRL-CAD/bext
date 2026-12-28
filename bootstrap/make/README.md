# bext-make

`bext-make` is a serial Windows make tool implemented with C++17 and Windows
APIs. It supports the NMake syntax used by the pinned Tcl, Tk, Itcl, Thread,
Itk, and Tktable builds. Its build needs CMake and the selected C++ compiler.
It has no Qt dependency.
The new implementation is available under the [MIT license](LICENSE).

The Intel stack builds and installs this tool privately before building the
Tcl family. MSVC continues to use its native NMake. MinGW uses its existing
GNU make recipes.

## Supported behavior

* Environment, file, and command-line macros; command-line precedence;
  recursive expansion, self-assignment, and text substitution.
* Nested preprocessing conditions, includes, messages, errors, and undefines.
  Expressions use signed 32-bit arithmetic. Embedded commands execute before
  logical operations, as required by the upstream configuration probes.
* Explicit targets, dependencies, timestamps, wildcard names, suffix rules,
  and directory inference rules. Batch inference rules execute serially for
  each requested target.
* Automatic variables, legacy `%s` source names, inline files, command prefixes,
  and recursive make.
  Recursive invocations retain command-line macro precedence.
* `/f`, `/n`, `/a`, `/s`, `/i`, `/k`, `/r`, and `/nologo`.

This is a scoped implementation, not a general replacement for every NMake
feature. Explicit double-colon rules, unrecognized directives, and unsupported
options are errors. Parallel execution and implicit compiler-specific default
rules are not provided. `/r` suppresses the default `CC` and `RC` macros.

Compiler selection in the makefiles is separate from the make interpreter.
The Intel recipes pass their compiler, linker, and librarian explicitly.
`SelectWindowsProbeTools.cmake` also adapts the staged `nmakehlp.c` helpers to
probe the tools selected by `BEXT_NMAKE_CC` and `BEXT_NMAKE_LINKER`.

## Build and test

From an initialized native compiler shell:

```powershell
cmake -S bootstrap/make -B build/native-make -G Ninja
cmake --build build/native-make
python bootstrap/make/tests/test_make.py build/native-make/bext-make.exe
```

Set `CMAKE_CXX_COMPILER` explicitly when selecting Intel or MinGW. The tool can
also be built with the source-CMake launchers. The behavioral tests cover
configuration probes, generated includes, macro precedence, inference,
incremental rebuilds, inline files, recursion, and error propagation. Actual
Tcl-family builds provide the integration checks.
