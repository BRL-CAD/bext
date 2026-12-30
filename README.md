# bext - External Dependencies for BRL-CAD

`bext` builds third-party libraries and helper tools used by
[BRL-CAD](https://github.com/BRL-CAD/brlcad).  By default it prefers suitable
system packages and builds local copies only when they are needed.

# Quick start

Clone the repository, configure with the official `auto` preset, and build:

```sh
git clone https://github.com/BRL-CAD/bext
cd bext
cmake --preset auto
cmake --build build/auto/Release --config Release --parallel 8
```

Submodules are populated on demand during configure.  For checkout and
platform setup details, see [INSTALL.md](INSTALL.md).

CMake 3.26 or newer supports both the presets and the raw configure equivalents
below. To build CMake from pinned source, substitute `./bext-cmake.sh` or
`.\bext-cmake.cmd` for `cmake` in both commands. See the
[tool bootstrap instructions](bootstrap/README.md) for prerequisites and
the [Python and Ninja selection rules](python/README.md).

# Optional bootstrap

If you want to fetch a given profile's source submodules up front
instead of letting configure fetch them on demand:

```sh
cmake -DPROFILE=auto -P CMake/BextBootstrap.cmake
cmake --preset auto
```

Use `LIST_ONLY=ON` to preview the selected submodules without fetching them,
and `GIT_SHALLOW_CLONE=ON` to specify shallow clones during bootstrap.

Both configure and bootstrap accept `BEXT_REPOSITORY_ROOT` for an alternate
repository root and `BEXT_GIT_REMAP=/path/to/mirrors.txt` for a reusable list of
per-dependency mirrors or upstreams.  Start with the commented
[mapping template](CMake/BextGitRemap.example).  See [alternate repositories and
offline mirrors](INSTALL.md#alternate-repositories-and-offline-mirrors) for
examples and inline overrides.

# How manual selection works

Build selection happens in three layers:

1. `USE_*` options decide which dependency families are in scope.
2. For in-scope packages, the default behavior is to use a suitable system
   package if one is found and build a local copy only when needed.
3. `ENABLE_<pkg>=ON` or `OFF` overrides one package explicitly.

Default `USE_*` values:

* `USE_BRLCAD=ON`
* `USE_GDAL=ON`
* `USE_QT=ON`
* `USE_TCL=ON`
* `USE_APPLESEED=OFF`
* `USE_OSPRAY=OFF`

`ENABLE_ALL=ON` changes step 2 by preferring local builds for packages in the
active `USE_*` groups.  It does not turn on groups whose `USE_*` option is
`OFF`.

When `bext` is driven from a BRL-CAD build, `BRLCAD_COMPONENTS` can further
narrow some BRL-CAD-related packages to only those needed by the requested
component set.
An explicit `ENABLE_<pkg>=OFF` prevents its local build even when that component
is selected or `ENABLE_ALL=ON`. It does not guarantee that a suitable system
package is installed.

`USE_BRLCAD` now includes STEPcode, OpenVDB, OpenCV, and Bullet. The former
`USE_BRLCAD_EXTRA` option has been removed; values left in an existing cache
or passed on the command line no longer control those packages. To skip their
local builds individually, use `ENABLE_STEPCODE=OFF`, `ENABLE_OPENVDB=OFF`,
`ENABLE_OPENCV=OFF`, and `ENABLE_BULLET=OFF`.

By default, applications compile the OpenVDB tool templates they use to reduce
OpenVDB build times. Set `-DOPENVDB_EXPLICIT_INSTANTIATION=ON` on supported
platforms to precompile those templates in OpenVDB and reduce downstream
compile times (at the expense of a much longer OpenVDB build.) Rebuild
consumers when changing the template setting.

# Experimental dependencies

Experimental integrations may use local source snapshots before a submodule
is adopted. Their wrappers are considered in the relevant active `USE_*`
groups, but an absent snapshot is skipped even with `ENABLE_ALL=ON`.
`ENABLE_<pkg>=OFF` or `DISABLE_<pkg>=ON` prevents its local build. An enabled
snapshot can appear after the first configure and be picked up on the next
one. Bootstrap does not fetch experimental sources.

Patched snapshots use `bext_patch_command` with a staged source copy. Unlike
adopted submodules registered with `PATCH_FILES`, snapshots have no automatic
patch-change tracking; recreate their dedicated test build after source or
patch edits. See [patch lists and rebuilds](MAINTAINING.md#patch-lists-and-rebuilds).

For preparing, declaring, and adopting a snapshot, see the
[maintainer guide](MAINTAINING.md#dependency-lifecycle) and its
[pugixml walkthrough](MAINTAINING.md#example-pugixml-from-local-snapshot-to-submodule).

## Kigumi for trimming plate BoTs

Place a snapshot of the BRL-CAD fork in `kigumi/kigumi`. Use its `brlcad`
branch. The upstream interface refines both operands and lacks the
`Corefine_mode::LEFT_ONLY` operation needed by `bot trim`. The fork supplies
its own C++17 exact kernel, Boost headers and detria triangulator.

Run these commands from the bext source directory to try the reviewed revision.

```sh
git clone --branch brlcad https://github.com/BRL-CAD/kigumi.git kigumi/kigumi
git -C kigumi/kigumi checkout --detach 0c666570fd74486ecf4ac6448217a0628b501317
cmake --preset auto -B build/kigumi-eval
cmake --build build/kigumi-eval --config Release --target KIGUMI_BLD-install
```

Omit the target to build the full bundle and point BRL-CAD's
`BRLCAD_EXT_DIR` at the bext build directory. Clear any previous
`BRLCAD_KIGUMI_SOURCE_DIR` override to test the installed package.
Use `-DENABLE_KIGUMI=OFF` to skip the local snapshot. BRL-CAD can also
use a system installation that passes its C++17 and one-sided corefinement
checks.

The install patch exports `kigumi::kigumi` through the standard
`find_package(kigumi CONFIG)` call. The target carries the strict floating-point
options and private include root. Link it only to the code using
Kigumi to keep its CGAL and Boost headers isolated.

## Obol for scene graph rendering

Place an Obol checkout in `obol/obol` to include it in the BRL-CAD dependency
group. To test the reviewed snapshot, run these commands from the bext source
directory.

```sh
git clone https://github.com/starseeker/obol.git obol/obol
git -C obol/obol checkout --detach 8bd92ccc79189e396d6e5f489e3b40124d674c20
cmake --preset auto -B build/obol
cmake --build build/obol --config Release --target OBOL_BLD-install
```

The wrapper installs the shared library, headers and `Obol::Obol` CMake
target. Obol detects system OpenGL and uses bext's OSMesa for software
rendering when bext builds it. No Obol submodules are needed. Omit
`--target OBOL_BLD-install` to build the full bundle for BRL-CAD and set
`BRLCAD_EXT_DIR` to the bext build directory. Use `-DENABLE_OBOL=OFF` to
skip the checkout.

## Open CASCADE for the FreeCAD importer

Place the upstream OCCT 8.0.2 source in `occt/OCCT` to include it in the
BRL-CAD dependency group. Run these commands from the bext source directory.

```sh
git clone --depth 1 --branch V8_0_2 https://github.com/Open-Cascade-SAS/OCCT.git occt/OCCT
cmake --preset auto -B build/occt -DCMAKE_BUILD_TYPE=Release
cmake --build build/occt --config Release
```

The wrapper builds `TKBRep` and its dependencies. Set
`-DOCCT_BUILD_TEST_TOOLKITS=ON` to also build the geometry construction
toolkits for BRL-CAD's `gcv_freecad` test. The build applies the install-layout
patch to its staged copy of the source. Point BRL-CAD's `BRLCAD_EXT_DIR` at
the bext build directory. When switching an existing BRL-CAD build from
a system Open CASCADE package to the bundle, clear any cached
`OpenCASCADE_DIR`. Use `-DENABLE_OCCT=OFF` to skip the local build.

## OpenQMC for quasi-Monte Carlo sampling

Place the upstream OpenQMC 0.7.1 source in `openqmc/OpenQMC` to include it in
the BRL-CAD dependency group. Run these commands from the bext source
directory.

```sh
git clone --depth 1 --branch v0.7.1 https://github.com/AcademySoftwareFoundation/openqmc.git openqmc/OpenQMC
cmake --preset auto -B build/openqmc -DCMAKE_BUILD_TYPE=Release
cmake --build build/openqmc --config Release
```

The wrapper installs OpenQMC's header-only CMake package with the portable
scalar implementation. Point BRL-CAD's `BRLCAD_EXT_DIR` at the bext build
directory and enable the consumer with `-DBRLCAD_ENABLE_QMC=ON`. Use
`-DENABLE_OPENQMC=OFF` to skip the local build. Add any integration patches to
`OPENQMC_PATCH_FILES` in `openqmc/CMakeLists.txt`; they are applied to the
staged build copy rather than the source snapshot.

## QuadriFlow for experimental quad remeshing

[QuadriFlow](https://github.com/hjwdzh/QuadriFlow) implements the method of
Jingwei Huang, Yichao Zhou, Matthias Niessner, Jonathan Shewchuk and Leonidas
Guibas, [QuadriFlow: A Scalable and Robust Method for Quadrangulation](https://doi.org/10.1111/cgf.13498)
(2018). Its field construction builds on Wenzel Jakob, Marco Tarini,
Daniele Panozzo and Olga Sorkine-Hornung,
[Instant Field-Aligned Meshes](https://rgl.epfl.ch/publications/Jakob2015Instant)
(2015), implemented in [Instant Meshes](https://github.com/wjakob/instant-meshes).

Place the standalone Boost-free library in `quadriflow/QuadriFlow`.
From the bext source directory, build it and its prerequisites with

```sh
git clone --branch brlcad https://github.com/BRL-CAD/QuadriFlow.git quadriflow/QuadriFlow
git -C quadriflow/QuadriFlow checkout --detach 393f8da239659ebc326de1085ead44ca98292a15
cmake --preset minimal -B build/quadriflow -DCMAKE_BUILD_TYPE=Release
cmake --build build/quadriflow --target QUADRIFLOW_BLD --config Release
```

The wrapper uses bext's bundled or system Eigen at build time. Consumers
can use `find_package(QuadriFlow CONFIG REQUIRED)` and link
`QuadriFlow::quadriflow`. Set `-DBUILD_STATIC_LIBS=ON` for the additional
`QuadriFlow::quadriflow_static` target. Use `-DENABLE_QUADRIFLOW=OFF` to
skip the local build.

## Metriko for quad layouts and NURBS charts

Saki Komikado's [Metriko](https://github.com/komietty/metriko) implements
[Quantized Global Parametrization](https://www.graphics.rwth-aachen.de/media/papers/campen_sa2015_qgp_medium.pdf)
by Marcel Campen, David Bommes and Leif Kobbelt (2015). The BRL-CAD
patches add feature-constrained NURBS charts that can also be built
directly from triangle connectivity.

Use a clean local snapshot of the BRL-CAD fork. The wrapper applies the
Eigen-only build, layout, NURBS and packaging patches to its build copy.
The `cxx17.patch` adapts both the remesher and the NURBS headers.
The chart extensions support compact grid growth and optional branch
guidance. Callers can supply an indexed skeleton with node positions,
neighbors and vertex assignments. Metriko has no dependency on GEL.
The Polyscope submodule is unnecessary.

```sh
git clone https://github.com/BRL-CAD/metriko.git metriko/metriko
git -C metriko/metriko checkout --detach 7932da98f2850924540bbac6fbb6bce736ebb23a
cmake --preset minimal -B build/metriko -DCMAKE_BUILD_TYPE=Release
cmake --build build/metriko --target METRIKO_BLD --config Release
```

Metriko is a header-only build dependency. Add the build's `noinstall`
prefix to `CMAKE_PREFIX_PATH`, use `find_package(Metriko CONFIG REQUIRED)`
and link `Metriko::metriko`. This target requires Eigen and C++17.
The remesher returns `metriko::QuadrangulationResult`. Use `auto` for the
result, check it before dereferencing and read `error()` on failure.
Consumers of the optional `metriko/nurbs` headers also supply openNURBS.
Use `-DENABLE_METRIKO=OFF` to skip this snapshot.

## Additional Qt modules

Set `QT_ADDITIONAL_MODULES` to an ordered list of Qt repository names. The
wrapper clones missing modules at the bundled Qt version and builds them in
the specified order, so dependencies must precede their consumers.  For
example, to build in support for QML and Qt3D you can specify:

```sh
cmake -S . -B build \
  -DQT_ADDITIONAL_MODULES="qtshadertools;qtdeclarative;qtscxml;qt3d"
```

Set `QT_ADDITIONAL_MODULE_DEPENDENCIES` to any bext projects that must be
built first. Module-specific CMake arguments may be supplied with
`QT_<MODULE>_CMAKE_ARGS`, where `<MODULE>` is the upper-case repository name.
For example, `QT_QT3D_CMAKE_ARGS=-DINPUT_qt3d_assimp=system` selects bext's
Assimp package when `ASSETIMPORT` is listed as an additional dependency.

Patch files named `<module>-*.patch` beside the Qt wrapper are applied to that
module automatically. Existing source directories are reused instead of being
cloned again.

# Official profiles

The supported configure entry points are:

* `auto` - standard BRL-CAD-oriented profile using suitable system packages
  when found
* `bundled` - standard BRL-CAD-oriented profile with bundled/local builds
  preferred for all active groups
* `minimal` - BRL-CAD dependency group without GDAL, Qt, Tcl/Tk,
  Appleseed, or OSPRay
* `everything` - all current groups enabled with bundled/local builds
  preferred throughout

`minimal` includes STEPcode, OpenVDB, OpenCV, and Bullet through `USE_BRLCAD`.
Use the individual `ENABLE_<pkg>=OFF` overrides above if those local builds
are not wanted.

Use them like this:

```sh
cmake --preset auto
cmake --preset bundled
cmake --preset minimal
cmake --preset everything
```

Build using the preset's build directory:

```sh
cmake --build build/auto/Release --config Release --parallel 8
```

# Raw configure equivalents

`auto`:

```sh
cmake ../bext -DCMAKE_BUILD_TYPE=Release
```

`bundled`:

```sh
cmake ../bext -DENABLE_ALL=ON -DCMAKE_BUILD_TYPE=Release
```

`minimal`:

```sh
cmake ../bext \
  -DUSE_GDAL=OFF \
  -DUSE_QT=OFF \
  -DUSE_TCL=OFF \
  -DCMAKE_BUILD_TYPE=Release
```

`everything`:

```sh
cmake ../bext \
  -DENABLE_ALL=ON \
  -DUSE_APPLESEED=ON \
  -DUSE_OSPRAY=ON \
  -DCMAKE_BUILD_TYPE=Release
```

# Resource and disk limits

Dependency compilation defaults to at most two jobs, with one concurrent link.
Set `BEXT_BUILD_JOBS` and `BEXT_LINK_JOBS` to change those limits. Ninja builds
share its global console pool for dependency configure, build, and install
steps, so an unrestricted outer `ninja` cannot launch several expensive
dependency builds simultaneously. Each CMake dependency also receives compile
and link pools; Qt and non-CMake wrappers use the same compilation limit.
With other generators, use `cmake --build ... --parallel 1` to limit outer
dependency concurrency as well.

For CI and builds on small disks, use a fresh build directory with
`BEXT_DISCARD_WORK=ON`:

```sh
cmake --preset bundled -B build/compact \
  -DBEXT_DISCARD_WORK=ON -DBEXT_BUILD_JOBS=2 -DBEXT_LINK_JOBS=1 \
  -DCMAKE_INSTALL_PREFIX="$PWD/out/compact"
cmake --build build/compact --parallel 1
```

This mode builds one dependency at a time and deletes its generated source
copy and compilation directory only after a successful install. Tcl/Tk/Itcl/Itk
working trees remain until finalization. Original dependency checkouts,
installed outputs, ExternalProject control files, logs, and the small configure
cache snapshots needed for installed SBOM selection are retained.
The install prefix can also remain at its default inside the build directory.
LLVM's own working tree must still fit on disk while LLVM is being built.

Repeat the build command to resume a failed build with the same inputs;
completed dependencies are skipped, and failed working trees remain available
for diagnosis. Logs are in `build/compact/bext-release-logs`, and available disk
space is reported after each successful dependency. Changes to sources,
configuration, toolchain flags, or job limits require a fresh build directory
and install prefix. Completed installed files must remain intact. This is a
build-time option; leave it off for ordinary incremental development.
With Ninja and Makefile generators, `clean` resets the recorded completion
state so the next build can reconstruct all dependencies.

The offline integration tests compile small dependencies and exercise cleanup,
failure recovery, deferred cleanup, input changes, and resource pools:

```sh
python3 CMake/tests/test_release_build.py -v
```

# Build outputs

By default, `CMAKE_INSTALL_PREFIX` is the build directory.  `bext` creates two
output trees under that prefix:

* `install/` - files intended to be bundled with downstream software
* `noinstall/` - build-only tools and compile-time-only assets
* `bext-install-manifest.json` - relative file classifications and the
  platform metadata and producer install prefixes needed by downstream
  staging builds
* `bext-install-exclude-manifest.json` - profile-driven downstream package
  exclusions and an audit trail for excluded and retained large files
* `bext-noinstall-manifest.json` - build-only files recorded by the current
  build; untracked residue is excluded from release archives
* `bext-build-component-manifest.json` - ownership of all tracked `install/`
  build inputs, including headers and tools excluded from downstream runtime
  packages
* `bext-package.build.spdx.json` and `bext-package.build.cdx.json` - the
  complete packaged bext product, covering both tracked output trees

The normal build finalizes bundled binaries after all dependency install steps.
It uses `strclear` and, where available, `plief` to remove stale build paths and
normalize RPATH-bearing files before writing the manifest.  Consumers should
continue to treat `install/` as read-only and perform their own staging-specific
path and RPATH edits on copied files.

The existing `bext.build.*` inventory remains install-only for BRL-CAD and
other redistribution consumers. The separate `bext-package.build.*` inventory
describes the reusable bext archive itself, including its native build tools
and incorporated vendored code.
The reusable archive keeps Bison, Qt tools and development headers available
for BRL-CAD compilation. The default `RUNTIME` profile and `REDISTRIBUTABLE`
policy apply to BRL-CAD's installation boundary, not to that build-support
archive. They exclude build tools and development files from BRL-CAD's runtime
install rules and binary packages.

See the [SBOM guide](SBOM.md) for source inventories, generation commands,
validation, and choosing the correct build inventory.

Source, build, and install directories may use symlink aliases.  The manifest's
`install_prefixes` array records both the requested and physical install roots,
so BRL-CAD can replace embedded paths even when it accesses the bundle through
a different alias or after the bundle has moved.  Rebuild `strclear` and finalize
the bundle after updating from a version that required physical paths.

The ELF integration regression builds a shared library and executable, finalizes
a bundle, moves it, and runs BRL-CAD's staging and install processing. It also
checks a pkg-config-based Find module through BRL-CAD's package wrapper, then
builds and runs its consumer. It requires CMake, Ninja, a C compiler, pkg-config,
and built copies of both helper tools:

```sh
cmake -DBRLCAD_SOURCE=../brlcad \
  -DSTRCLEAR=build/noinstall/bin/strclear -DPLIEF=build/noinstall/bin/plief \
  -P tests/symlink_paths.cmake
```

The normal build also generates a dependency graph in the build directory as
`bext.dot`.  When Graphviz `dot` is available, the build also emits rendered
forms such as `bext.svg`, `bext.png`, and `bext.pdf`.

When BRL-CAD consumes a `bext` build, `BRLCAD_EXT_DIR` should point at the
parent directory containing both `install/` and `noinstall/`.

# Using the build outputs with BRL-CAD

If you used the `auto` preset, `BRLCAD_EXT_DIR` should be
`../bext/build/auto/Release`.
Configure BRL-CAD with:

```sh
git clone https://github.com/BRL-CAD/brlcad
mkdir brlcad_build
cd brlcad_build
cmake ../brlcad -DBRLCAD_EXT_DIR=../bext_build -DCMAKE_BUILD_TYPE=Release
cmake --build . --config Release --parallel 8
```

If you built Qt in `bext`, also enable Qt in BRL-CAD:

```sh
cmake ../brlcad \
  -DBRLCAD_EXT_DIR=../bext_build \
  -DBRLCAD_ENABLE_QT=ON \
  -DCMAKE_BUILD_TYPE=Release
```

# More information

* [INSTALL.md](INSTALL.md) - platform prerequisites, checkout options, and
  setup caveats
* [SBOM.md](SBOM.md) - generate, select, and validate source and build SBOMs
* [DEPENDENCIES.md](DEPENDENCIES.md) - package-to-group reference, output
  classification, and dependency addition workflow
* [MAINTAINING.md](MAINTAINING.md) - dependency lifecycle, wrapper conventions,
  validation, and troubleshooting
* [XMIN.md](XMIN.md) - testing-only headless X11 support using Xmin
