#------------------------------------------------------------------------------
# Management of External Libraries
#
# Large scale computer graphics tools such as BRL-CAD depend on a variety of
# external libraries and tools - rather than fail if those requirements are not
# satisfied by a system's available packages, we build local copies at need.
#
# There are three overall approaches to the handling of these
# dependencies:
#
# 1.  Auto - detect system libraries and use them if suitable, otherwise build
#     and use the local copy.  This is the default approach.
#
# 2.  Bundled - regardless of system conditions, build and use all bundled
#     libraries.
#
# 3.  System - fail to build if the system libraries do not satisfy
#     requirements.  This is primarily useful for distributions that want to
#     ensure packages are using external libraries.
#
# In addition to the broad toplevel control, individual libraries can also be
# overridden - for example, if the toplevel setting is for Bundled libs, it is
# still possible to request a system library in individual cases.
#------------------------------------------------------------------------------

cmake_minimum_required(VERSION 3.26)

project(BEXT)

set(BEXT_PACKAGE_PROFILE "RUNTIME" CACHE STRING
  "Downstream package profile: RUNTIME, SDK, or COMPLETE")
set_property(CACHE BEXT_PACKAGE_PROFILE PROPERTY STRINGS RUNTIME SDK COMPLETE)
string(TOUPPER "${BEXT_PACKAGE_PROFILE}" BEXT_PACKAGE_PROFILE)
set(BEXT_PACKAGE_PROFILE "${BEXT_PACKAGE_PROFILE}" CACHE STRING
  "Downstream package profile: RUNTIME, SDK, or COMPLETE" FORCE)
if(NOT BEXT_PACKAGE_PROFILE MATCHES "^(RUNTIME|SDK|COMPLETE)$")
  message(FATAL_ERROR "Invalid BEXT_PACKAGE_PROFILE: ${BEXT_PACKAGE_PROFILE}")
endif()

set(BEXT_PACKAGE_LICENSE_POLICY "REDISTRIBUTABLE" CACHE STRING
  "Downstream package license policy: REDISTRIBUTABLE or UNRESTRICTED")
set_property(CACHE BEXT_PACKAGE_LICENSE_POLICY PROPERTY STRINGS
  REDISTRIBUTABLE UNRESTRICTED)
string(TOUPPER "${BEXT_PACKAGE_LICENSE_POLICY}" BEXT_PACKAGE_LICENSE_POLICY)
set(BEXT_PACKAGE_LICENSE_POLICY "${BEXT_PACKAGE_LICENSE_POLICY}" CACHE STRING
  "Downstream package license policy: REDISTRIBUTABLE or UNRESTRICTED" FORCE)
if(NOT BEXT_PACKAGE_LICENSE_POLICY MATCHES "^(REDISTRIBUTABLE|UNRESTRICTED)$")
  message(FATAL_ERROR
    "Invalid BEXT_PACKAGE_LICENSE_POLICY: ${BEXT_PACKAGE_LICENSE_POLICY}")
endif()

option(BEXT_PACKAGE_FILTER_LARGE_UNUSED
  "Exclude large files declared unused by runtime packages" ON)
set(BEXT_PACKAGE_LARGE_FILE_THRESHOLD_MB "25" CACHE STRING
  "Size threshold in MiB for package filtering and audit reporting")
if(NOT BEXT_PACKAGE_LARGE_FILE_THRESHOLD_MB MATCHES "^[0-9]+$")
  message(FATAL_ERROR
    "BEXT_PACKAGE_LARGE_FILE_THRESHOLD_MB must be a nonnegative integer")
endif()

# With this policy the ExternalProject_Add() STEP_TARGETS option, and the
# ExternalProject_Add_StepTargets() function, can be used to create build
# targets for individual steps of an external project.  We make use of
# this feature, so we require at least CMake 3.19
if (POLICY CMP0114)
  cmake_policy(SET CMP0114 NEW)
endif (POLICY CMP0114)

# Require at least C++17 - some of the targeted dependencies require this.
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# Location of CMake modules.  It is common for us to mod Find* package scripts
# to respect *_ROOT variable settings, necessary when having CMake builds
# target locally bundled copies of libraries rather than system installed
# versions.
list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/CMake")

#------------------------------------------------------------------------------
# To match the BRL-CAD configurations, limit bext builds to a single type

# Normalize the build type capitalization
if(CMAKE_BUILD_TYPE)
  string(TOUPPER "${CMAKE_BUILD_TYPE}" BUILD_TYPE_UPPER)
  if ("${BUILD_TYPE_UPPER}" STREQUAL "RELEASE")
    set(CMAKE_BUILD_TYPE "Release" CACHE STRING "Build Type" FORCE)
  endif ("${BUILD_TYPE_UPPER}" STREQUAL "RELEASE")
  if ("${BUILD_TYPE_UPPER}" STREQUAL "DEBUG")
    set(CMAKE_BUILD_TYPE "Debug" CACHE STRING "Build Type" FORCE)
  endif ("${BUILD_TYPE_UPPER}" STREQUAL "DEBUG")
endif(CMAKE_BUILD_TYPE)

# CMake configuration types need to be overridden.  If a CMAKE_BUILD_TYPE
# has been specified, use that - otherwise default to Debug.
if(CMAKE_CONFIGURATION_TYPES)
  if (CMAKE_BUILD_TYPE)
    set(CMAKE_CONFIGURATION_TYPES "${CMAKE_BUILD_TYPE}" CACHE STRING "Force a single build type" FORCE)
  else (CMAKE_BUILD_TYPE)
    set(CMAKE_CONFIGURATION_TYPES "Debug" CACHE STRING "Force a single build type" FORCE)
    set(CMAKE_BUILD_TYPE "Debug" CACHE STRING "Build Type" FORCE)
  endif (CMAKE_BUILD_TYPE)
endif(CMAKE_CONFIGURATION_TYPES)

mark_as_advanced(CMAKE_BUILD_TYPE)
mark_as_advanced(CMAKE_CONFIGURATION_TYPES)

# Frameworks are deprecated in CMake, so avoid finding them
set(CMAKE_FIND_FRAMEWORK NEVER)

#------------------------------------------------------------------------------
# Once we do a run, we want our ENABLE_ALL setting to be consistent in
# subsequent CMake runs
if (ENABLE_ALL)
  set(ENABLE_ON "ON" CACHE BOOL "Enable all local versions of packages")
else (ENABLE_ALL)
  set(ENABLE_ON "OFF" CACHE BOOL "Prefer system versions of packages")
endif (ENABLE_ALL)

#------------------------------------------------------------------------------
# We do NOT want CMake looking in the User Package Registry - have encountered
# at least one case where stale or incorrect information there has resulted in
# an incorrect include directory for Eigen based on bext build info.
#
# TODO - may want/need to pass this as a -D argument to the ExternalProject_Add
# calls as well...
set(CMAKE_FIND_USE_PACKAGE_REGISTRY FALSE)

# If we're not multiconfig and the user hasn't specified something, go with
# Release mode.  We're generally looking to bundle these as if they were system
# libraries, so that's going to mean we want release configurations.
if (NOT CMAKE_CONFIGURATION_TYPES AND NOT DEFINED CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Release)
endif (NOT CMAKE_CONFIGURATION_TYPES AND NOT DEFINED CMAKE_BUILD_TYPE)

# If the user hasn't specified it otherwise, build the static libraries too
if (NOT DEFINED BUILD_STATIC_LIBS)
  set(BUILD_STATIC_LIBS ON)
endif (NOT DEFINED BUILD_STATIC_LIBS)

# Define some variables
if(NOT DEFINED BIN_DIR)
  set(BIN_DIR bin)
endif(NOT DEFINED BIN_DIR)
if(NOT DEFINED INCLUDE_DIR)
  set(INCLUDE_DIR include)
endif(NOT DEFINED INCLUDE_DIR)
if(NOT DEFINED LIB_DIR)
  set(LIB_DIR lib)
endif(NOT DEFINED LIB_DIR)
if(NOT DEFINED DATA_DIR)
  set(DATA_DIR share)
endif(NOT DEFINED DATA_DIR)

# install is the target for projects that will be incorporated into parent
# software binary distributions.  For tools like astyle and plief that are
# build tools only, we instead place them in noinstall.  We need a parent
# directory to hold both of these outputs, and we want it to be in a standard
# location that other projects will know to look for.

# Default to the build directory for output and installation
if (CMAKE_INSTALL_PREFIX_INITIALIZED_TO_DEFAULT)
  set (CMAKE_INSTALL_PREFIX "${CMAKE_BINARY_DIR}" CACHE PATH "default install path" FORCE)
endif (CMAKE_INSTALL_PREFIX_INITIALIZED_TO_DEFAULT)

# Make sure subsequent configures stick with the same installation path, whether specified or not
set(CMAKE_INSTALL_PREFIX "${CMAKE_INSTALL_PREFIX}" CACHE PATH "Calculated or specified install prefix" FORCE)

message("prefix is ${CMAKE_INSTALL_PREFIX}")

set(CMAKE_BUNDLE_INSTALL_PREFIX "${CMAKE_INSTALL_PREFIX}/install" CACHE PATH "Outputs for bundling" FORCE)
set(CMAKE_NOBUNDLE_INSTALL_PREFIX "${CMAKE_INSTALL_PREFIX}/noinstall" CACHE PATH "Build tools NOT intended for bundling" FORCE)
file(MAKE_DIRECTORY "${CMAKE_BUNDLE_INSTALL_PREFIX}")
file(MAKE_DIRECTORY "${CMAKE_NOBUNDLE_INSTALL_PREFIX}")

# We want to install the license files where BRL-CAD expects them
# to be
set(DOC_LICENSE_DIR ${CMAKE_BUNDLE_INSTALL_PREFIX}/share/doc/legal/other)
file(MAKE_DIRECTORY ${DOC_LICENSE_DIR})

#---------------------------------------------------------------------
# By default, changes in ExternalProject_Add directories won't trigger
# rebuilding of those targets.  Setting this to 1 changes that, but at the
# expense of running the build step every time.  This may be fast if there is
# nothing to update in the project, but it will be slower than skipping the
# step completely.
if (NOT DEFINED EXT_BUILD_ALWAYS)
  set(EXT_BUILD_ALWAYS 1)
endif (NOT DEFINED EXT_BUILD_ALWAYS)

# The verbosity of the ExtProject stages is controlled by log options - they
# can either output to the console or to log files.  We establish a top level
# control for this - by default these outputs are logged, but if the verbose
# flag is set they will be printed to the console during build (useful in
# scenarios such as CI build runners, where it is advantageous to capture as
# much output as possible in the top level log.
if (EXT_BUILD_VERBOSE)
  set(EXT_BUILD_QUIET OFF)
else (EXT_BUILD_VERBOSE)
  set(EXT_BUILD_QUIET ON)
endif (EXT_BUILD_VERBOSE)

# Use the superbuild pattern (see, for example,
# https://www.kitware.com/cmake-superbuilds-git-submodules) via CMake's
# ExternalProject_Add feature to manage 3rd party builds
include(ExternalProject)

# ExternalProject source convention:
#   * Use SOURCE_DIR for an existing submodule built directly in place when no
#     source patching or staging is needed.
#   * Use a local URL when patching a submodule, so ExternalProject stages a
#     build-tree copy before PATCH_COMMAND and other source modifications run.
#   * A large source tree such as Qt6 is built in place when unmodified, but is
#     staged when caller-supplied patches must be applied.
# Do not replace URL with SOURCE_DIR merely to avoid the local URL spelling;
# that can cause patches or generated-file changes to modify the checkout.

# In case we need to pass some sort of reasonable parallel
# flag to a build system, check our processor count
include(ProcessorCount)
ProcessorCount(N)
math(EXPR pcnt "${N} / 2")
if (NOT pcnt)
  set(pcnt 1)
endif (NOT pcnt)
# Large C++ dependency builds can exhaust memory well before all cores are busy.
if (pcnt GREATER 2)
  set(pcnt 2)
endif ()
set(BEXT_BUILD_JOBS "${pcnt}" CACHE STRING "Parallel jobs for dependency builds")
if (NOT BEXT_BUILD_JOBS MATCHES "^[1-9][0-9]*$")
  message(FATAL_ERROR "BEXT_BUILD_JOBS must be a positive integer")
endif ()
set(pcnt "${BEXT_BUILD_JOBS}")

include("${CMAKE_CURRENT_SOURCE_DIR}/CMake/BextReleaseBuild.cmake")

# External projects driven by a direct make invocation set their own -j value
# below.  Do not also pass down the top-level generator's jobserver state:
# GNU make encodes it in MAKEFLAGS using options that other make variants
# (notably FreeBSD make) do not understand.
# ICU requires GNU make, so prefer it when it has a distinct program name.
find_program(BEXT_MAKE_EXECUTABLE NAMES gmake gnumake make)
if (NOT BEXT_MAKE_EXECUTABLE)
  set(BEXT_MAKE_EXECUTABLE make)
endif ()
set(BEXT_MAKE_COMMAND
  ${CMAKE_COMMAND} -E env --unset=MAKEFLAGS --unset=MFLAGS ${BEXT_MAKE_EXECUTABLE}
  )
set(BEXT_TCL_MAKE_COMMAND ${BEXT_MAKE_COMMAND})
if (MINGW AND CMAKE_HOST_WIN32)
  set(BEXT_TCL_CONFIGURE_ENV "${CMAKE_BINARY_DIR}/CMakeFiles/BextMsysConfigure.cmake")
  configure_file(CMake/BextMsysConfigure.cmake.in "${BEXT_TCL_CONFIGURE_ENV}" @ONLY)
  # Tcl's package builds execute the just-built interpreter, which may need
  # DLLs from the bundle (for example bext's zlib).
  set(BEXT_TCL_MAKE_COMMAND ${CMAKE_COMMAND} -E env --unset=MAKEFLAGS --unset=MFLAGS
    --modify "PATH=path_list_prepend:${CMAKE_BUNDLE_INSTALL_PREFIX}/${BIN_DIR}" ${BEXT_MAKE_EXECUTABLE})
endif ()

# We want to pass the build type option to CMake builds if we're not using a
# multiconfig generator - define a variable that will either be empty or define
# the desired CMake line based on GENERATOR_IS_MULTI_CONFIG (see
# https://gitlab.kitware.com/cmake/cmake/-/issues/20921)
get_property(isMultiConfig GLOBAL PROPERTY GENERATOR_IS_MULTI_CONFIG)
set(BUILD_TYPE_SPECIFIER)
if (NOT isMultiConfig)
  set(BUILD_TYPE_SPECIFIER "-DCMAKE_BUILD_TYPE=${CMAKE_BUILD_TYPE}")
endif (NOT isMultiConfig)

# With MSVC, some non-CMake subbuilds need the vcvars bat file to set up their
# environment.  Always reinitialize the generated wrappers: a parent shell such
# as Git Bash can reorder PATH while leaving Visual Studio's environment markers
# intact.  The wrappers put Visual C++'s tools first so a POSIX utility named
# link cannot shadow the Windows linker.
if(MSVC AND CMAKE_C_COMPILER_ID STREQUAL "IntelLLVM")
  # The oneAPI shell already supplies Intel's required platform headers and
  # libraries. Do not locate cl or reinitialize a different compiler's shell.
  get_filename_component(BEXT_WINDOWS_MAKE_PATH "${CMAKE_C_COMPILER}" DIRECTORY)
  string(APPEND BEXT_WINDOWS_MAKE_PATH ";${BEXT_WINDOWS_MAKE_PATH}/compiler")
  get_filename_component(_bext_nmake_cc "${CMAKE_C_COMPILER}" NAME)
  set(BEXT_WINDOWS_MAKE_COMPILER_ARGS
    " CC=\\\"${_bext_nmake_cc} -fuse-ld=lld\\\" link32=lld-link.exe lib32=llvm-lib.exe")
  set(BEXT_WINDOWS_ENVIRONMENT_COMMAND
    "set \\\"BEXT_NMAKE_CC=${_bext_nmake_cc}\\\"\\nset \\\"BEXT_NMAKE_LINKER=lld-link.exe\\\"\\nset \\\"BEXT_NMAKE_LIBRARIAN=llvm-lib.exe\\\"")
  set(BEXT_WINDOWS_PROBE_INPUTS "${CMAKE_SOURCE_DIR}/CMake/SelectWindowsProbeTools.cmake")
  set(BEXT_WINDOWS_PROBE_PATCH COMMAND "${CMAKE_COMMAND}"
    "-DSourceDirectory:PATH=<SOURCE_DIR>" -P "${BEXT_WINDOWS_PROBE_INPUTS}")
elseif(MSVC)

  if(CMAKE_SIZEOF_VOID_P EQUAL 8)
    set(BEXT_MSVC_TARGET_ARCH x64)
  else(CMAKE_SIZEOF_VOID_P EQUAL 8)
    set(BEXT_MSVC_TARGET_ARCH x86)
  endif(CMAKE_SIZEOF_VOID_P EQUAL 8)

  get_filename_component(BEXT_MSVC_COMPILER_BIN_DIR "${CMAKE_C_COMPILER}" DIRECTORY)
  if(NOT EXISTS "${BEXT_MSVC_COMPILER_BIN_DIR}/cl.exe")
    # An MSVC-compatible compiler can live outside Visual Studio. Find
    # the Visual C++ tools that supply nmake, link.exe, and vcvars.
    get_filename_component(_bext_msvc_linker_dir "${CMAKE_LINKER}" DIRECTORY)
    find_program(_bext_msvc_cl NAMES cl HINTS "${_bext_msvc_linker_dir}" NO_CACHE REQUIRED)
    get_filename_component(BEXT_MSVC_COMPILER_BIN_DIR "${_bext_msvc_cl}" DIRECTORY)
  endif()
  set(COMPILER_DIR "${BEXT_MSVC_COMPILER_BIN_DIR}")
  get_filename_component(COMPILER_ROOT "${COMPILER_DIR}" NAME)
  set(VCVARS_BAT "${COMPILER_DIR}/vcvars${COMPILER_ROOT}.bat")
  if(NOT EXISTS "${VCVARS_BAT}")
    # Try the VS2017 location (https://stackoverflow.com/q/43372235)
    set(COMPILER_ROOT "")
    foreach(DIRS RANGE 0 5)
      get_filename_component(COMPILER_DIR "${COMPILER_DIR}" DIRECTORY)
    endforeach(DIRS RANGE 0 5)
    set(COMPILER_DIR "${COMPILER_DIR}/Auxiliary/Build")
    if(BEXT_MSVC_TARGET_ARCH STREQUAL "x64")
      set(VCVARS_BAT "${COMPILER_DIR}/vcvars64.bat")
    else(BEXT_MSVC_TARGET_ARCH STREQUAL "x64")
      set(VCVARS_BAT "${COMPILER_DIR}/vcvars32.bat")
    endif(BEXT_MSVC_TARGET_ARCH STREQUAL "x64")
    if(NOT EXISTS "${VCVARS_BAT}")
      message(FATAL_ERROR "Could not find vcvars bat file in ${COMPILER_DIR}")
    endif(NOT EXISTS "${VCVARS_BAT}")
  endif(NOT EXISTS "${VCVARS_BAT}")

  set(BEXT_WINDOWS_MAKE_PATH "${BEXT_MSVC_COMPILER_BIN_DIR}")
  set(BEXT_WINDOWS_MAKE_COMPILER_ARGS "")
  set(BEXT_WINDOWS_ENVIRONMENT_COMMAND "call \\\"${VCVARS_BAT}\\\"")

endif()

# Native Tcl-family recipes use the NMake supplied by the required C++ tools.
if(MSVC)
  find_program(BEXT_WINDOWS_MAKE_EXECUTABLE NAMES nmake.exe
    HINTS "${BEXT_MSVC_COMPILER_BIN_DIR}"
      "$ENV{VCToolsInstallDir}/bin/Hostx64/x64" NO_CACHE)
  if(NOT BEXT_WINDOWS_MAKE_EXECUTABLE)
    message(FATAL_ERROR
      "NMake from Microsoft C++ Build Tools is required for native Windows Tcl builds. Initialize the C++ tools and selected compiler environment before configuring.")
  endif()
endif()

# If configurations change after a build has been performed, we don't
# automatically scrub a pre-existing output directory to remove the files from
# the newly disabled components.  This variable records whether we need to warn
# the user about this.
set(STALE_INSTALL_WARN FALSE)

# Gather graph generation inputs from the existing source-of-truth files.
file(GLOB BEXT_GRAPH_PROJECT_FILES
  RELATIVE "${CMAKE_SOURCE_DIR}"
  "*/*.deps"
  "*/BextPackage.cmake"
  "*/CMakeLists.txt"
)
list(REMOVE_DUPLICATES BEXT_GRAPH_PROJECT_FILES)
list(SORT BEXT_GRAPH_PROJECT_FILES)


###############################################################################
# Include some utility macros and functions to reduce boilerplate code needed
# in dependency CMakeLists.txt files
###############################################################################
include("${CMAKE_CURRENT_SOURCE_DIR}/CMake/Utils.cmake")
bext_windows_long_path_check("${CMAKE_SOURCE_DIR}")
include("${CMAKE_CURRENT_SOURCE_DIR}/CMake/BextDependencyInventory.cmake")
include("${CMAKE_CURRENT_SOURCE_DIR}/CMake/BextVex.cmake")

# Load shared settings before wrappers select implementation-coupled stacks.
file(GLOB BEXT_PACKAGE_SETTINGS CONFIGURE_DEPENDS
  "${CMAKE_CURRENT_SOURCE_DIR}/*/BuildSettings.cmake")
foreach(package_settings IN LISTS BEXT_PACKAGE_SETTINGS)
  include("${package_settings}")
endforeach()


###############################################################################
# There are a large number of external packages that may need to be built -
# some of these are "dependencies of dependencies" which may be needed only if
# specific high level capabilities are sought.  In order to try to make clear
# *why* various packages are present (and make it easier to skip building them
# if a particular high level feature is not of interest) we create options used
# as "tags" that control adding packages.  If at least one of the tags for a
# given package is set, that package will be built.
###############################################################################
option(USE_APPLESEED    "Appleseed rendering system"                 OFF)
option(USE_BRLCAD       "BRL-CAD dependencies"                       ON)
option(USE_GDAL         "GDAL terrain support"                       ON)
option(USE_OSPRAY       "OSPRay rendering system"                    OFF)
option(USE_QT           "Qt graphical toolkit support"               ON)
option(USE_TCL          "Tcl/Tk support"                             ON)

set(BEXT_SBOM_ALLOW_DIRTY_DEFAULT ON)
find_program(BEXT_SBOM_GIT_EXECUTABLE NAMES git NO_CACHE)
if (BEXT_SBOM_GIT_EXECUTABLE)
  set(bext_release_ref_result 1)
  set(bext_release_refs "")
  execute_process(
    COMMAND "${BEXT_SBOM_GIT_EXECUTABLE}" symbolic-ref --quiet --short HEAD
    WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}"
    RESULT_VARIABLE bext_branch_result
    OUTPUT_VARIABLE bext_branch
    OUTPUT_STRIP_TRAILING_WHITESPACE
  )
  if (bext_branch_result EQUAL 0)
    if (bext_branch MATCHES "^rel-" OR bext_branch STREQUAL "RELEASE")
      set(BEXT_SBOM_ALLOW_DIRTY_DEFAULT OFF)
    endif()
  else()
    execute_process(
      COMMAND "${BEXT_SBOM_GIT_EXECUTABLE}" for-each-ref
        "--format=%(refname)" "--points-at=HEAD"
        "refs/remotes/*/rel-*" "refs/remotes/*/RELEASE"
      WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}"
      RESULT_VARIABLE bext_release_ref_result
      OUTPUT_VARIABLE bext_release_refs
      OUTPUT_STRIP_TRAILING_WHITESPACE
    )
  endif()
  execute_process(
    COMMAND "${BEXT_SBOM_GIT_EXECUTABLE}" tag --points-at HEAD --list
      "rel-*" "RELEASE"
    WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}"
    RESULT_VARIABLE bext_tag_result
    OUTPUT_VARIABLE bext_tags
    OUTPUT_STRIP_TRAILING_WHITESPACE
  )
  if ((bext_release_ref_result EQUAL 0 AND bext_release_refs)
      OR (bext_tag_result EQUAL 0 AND bext_tags))
    set(BEXT_SBOM_ALLOW_DIRTY_DEFAULT OFF)
  endif()
endif ()
option(BEXT_SBOM_ALLOW_DIRTY
  "Allow non-release SBOMs from dirty source trees"
  ${BEXT_SBOM_ALLOW_DIRTY_DEFAULT})
unset(BEXT_SBOM_ALLOW_DIRTY_DEFAULT)
unset(BEXT_SBOM_GIT_EXECUTABLE)
unset(bext_branch)
unset(bext_branch_result)
unset(bext_release_ref_result)
unset(bext_release_refs)
unset(bext_tag_result)
unset(bext_tags)

# An Xmin prefix selects a coherent toolkit build profile.  Individual
# dependency logic applies the version-matched patches only when that
# dependency is selected for a local build.
set(BEXT_XMIN_ROOT "" CACHE PATH "Installed Xmin SDK used by bundled Tk and Qt")
if (BEXT_XMIN_ROOT)
  if (NOT UNIX OR APPLE)
    message(FATAL_ERROR "The bext Xmin profile currently requires Linux or BSD")
  endif ()
  if (NOT IS_DIRECTORY "${BEXT_XMIN_ROOT}")
    message(FATAL_ERROR "BEXT_XMIN_ROOT is not an installed SDK: ${BEXT_XMIN_ROOT}")
  endif ()
  file(REAL_PATH "${BEXT_XMIN_ROOT}" BEXT_XMIN_ROOT)
  set(BEXT_XMIN_ROOT "${BEXT_XMIN_ROOT}" CACHE PATH "Installed Xmin SDK used by bundled Tk and Qt" FORCE)
endif ()

# A caller that has already selected a system X11 (BRL-CAD passes its FindX11
# results) supplies its directories here.  Dependencies with their own X11
# search, such as Tk's autoconf, would otherwise miss installations outside
# the default locations or select a different X11 than the caller's build.
set(BEXT_X11_INCLUDE_DIR "" CACHE PATH "System X11 include directory used by bundled Tk")
set(BEXT_X11_LIBRARY_DIR "" CACHE PATH "System X11 library directory used by bundled Tk")
if (BEXT_X11_INCLUDE_DIR OR BEXT_X11_LIBRARY_DIR)
  if (NOT BEXT_X11_INCLUDE_DIR OR NOT BEXT_X11_LIBRARY_DIR)
    message(FATAL_ERROR "BEXT_X11_INCLUDE_DIR and BEXT_X11_LIBRARY_DIR must be set together")
  endif ()
  if (BEXT_XMIN_ROOT)
    message(FATAL_ERROR "A system X11 cannot be combined with BEXT_XMIN_ROOT")
  endif ()
  foreach (x11_dir_var BEXT_X11_INCLUDE_DIR BEXT_X11_LIBRARY_DIR)
    if (NOT IS_DIRECTORY "${${x11_dir_var}}")
      message(FATAL_ERROR "${x11_dir_var} is not a directory: ${${x11_dir_var}}")
    endif ()
    file(REAL_PATH "${${x11_dir_var}}" x11_dir_real)
    set_property(CACHE ${x11_dir_var} PROPERTY VALUE "${x11_dir_real}")
  endforeach ()
endif ()


###############################################################################
# Applying patch files cross platform is a challenging problem due to the
# shortage of portable tools and issues with LF vs CRLF files - see
# https://gitlab.kitware.com/cmake/cmake/-/issues/16854 for more background on
# this.  We need to address the patch build tool first thing, since any of the
# other ExternalProject_Add builds that follow may depend on it.
###############################################################################
add_project(patch)

add_project(flexbison GROUPS "APPLESEED;OSPRAY")

# ISPC requires GNU-compatible m4 behavior.  Prefer a system m4 when one is
# available, and otherwise build the portable OpenBSD implementation after its
# Flex and Bison prerequisites have been resolved.
add_project(m4 GROUPS "OSPRAY")

###############################################################################
# Build tools are used during compilation, but are not bundled or distributed
# with binary packages.  We group these tools here for convenience.  Unlike the
# build targets intended for distribution, these outputs are all
# targeted to the noinstall subdirectory.
###############################################################################
add_project(astyle GROUPS "BRLCAD")
add_project(lemon GROUPS "BRLCAD")
add_project(re2c GROUPS "BRLCAD")
add_project(perplex GROUPS "BRLCAD")
# Finalization classifies and sanitizes every bundle with strclear, regardless
# of which consumer group selected the installed dependencies.
add_project(strclear)

# ELF finalization uses LIEF through plief for binary classification and RPATH
# repair.  Their project logic limits local builds to supported host platforms.
add_project(lief)
add_project(plief)

###############################################################################
# Build logic is broken out per-library, but the ordering is important.  Some
# libraries will depend on others listed here (for example, we want openNURBS
# to use our bundled zlib if it is enabled.) Developers adding, reordering or
# removing dependencies here need to make sure they are aware of impact they
# may be having on other external projects in other files.
###############################################################################

include(CMake/BextBuildTools.cmake)
set(bext_python_needed OFF)
if(USE_APPLESEED OR USE_OSPRAY OR (USE_QT AND (QT_ADDITIONAL_MODULES OR ENABLE_PYTHON)))
  set(bext_python_needed ON)
  bext_select_build_tool(PYTHON)
  if(ENABLE_PYTHON)
    if(DISABLE_ZLIB OR (DEFINED ENABLE_ZLIB AND NOT ENABLE_ZLIB))
      message(FATAL_ERROR "The private Python build requires bundled zlib")
    endif()
    set(ENABLE_ZLIB ON)
  endif()
endif()

# zlib-ng compatibility compression/decompression library
add_project(zlib-ng GROUPS "APPLESEED;BRLCAD;OSPRAY;QT;TCL")

# Private Python interpreter used by dependency build systems
if(bext_python_needed)
  add_project(python GROUPS "APPLESEED;OSPRAY;QT")
endif()
unset(bext_python_needed)

# Ninja build executor used by LLVM and other large dependency builds
if(USE_APPLESEED OR USE_OSPRAY)
  bext_select_build_tool(NINJA)
endif()
add_project(ninja GROUPS "APPLESEED;OSPRAY")

# LLVM - code generation support, add it as EARLY as possible
# https://llvm.org/
add_project(llvm GROUPS "APPLESEED;OSPRAY")

# zstd - fast lossless compression library
# https://github.com/facebook/zstd
add_project(zstd GROUPS "APPLESEED;OSPRAY;BRLCAD")

# minizip-ng - zip manipulation library written in C
# https://github.com/zlib-ng/minizip-ng
add_project(minizip-ng GROUPS "APPLESEED;BRLCAD")

# Kigumi - optional local source for plate BoT trimming
add_project(kigumi GROUPS "BRLCAD")

# OCCT - optional local source for the FreeCAD importer
add_project(occt GROUPS "BRLCAD")

# OpenQMC - optional local source for quasi-Monte Carlo sampling
add_project(openqmc GROUPS "BRLCAD")

# LZ4 - lossless compression algorithm
# https://github.com/lz4/lz4
add_project(lz4 GROUPS "APPLESEED")

# libdeflate fast, whole-buffer DEFLATE-based compression
# https://github.com/ebiggers/libdeflate
add_project(deflate GROUPS "APPLESEED;BRLCAD")

# fmt  - formatting library providing an alternative to C++ iostreams
# https://github.com/fmtlib/fmt
add_project(fmt GROUPS "APPLESEED")

# yaml-cpp - YAML parser and emitter in C++ matching the YAML 1.2 spec
# https://github.com/jbeder/yaml-cpp
add_project(yaml-cpp GROUPS "APPLESEED")

# pystring - collection of C++ functions which match the interface and behavior
# of python's string class methods
# https://github.com/imageworks/pystring
add_project(pystring GROUPS "APPLESEED")

# Henry Spencer's regular expression matching library
# https://github.com/BRL-CAD/regex
add_project(regex GROUPS "BRLCAD")

# expat - library for parsing XML 1.0 Fourth Edition
# https://github.com/libexpat/libexpat
add_project(expat GROUPS "APPLESEED;BRLCAD")

# International Components for Unicode
# https://github.com/unicode-org/icu
add_project(icu GROUPS "APPLESEED")

# Xerces-C++ - a validating XML parser
# https://xerces.apache.org/xerces-c/
add_project(xerces-c GROUPS "APPLESEED")

# PCRE2 - Perl-compatible regular expressions
# https://github.com/BRL-CAD/pcre2
add_project(pcre2 GROUPS "APPLESEED")

# netpbm library - support for pnm,ppm,pbm, etc. image files
# http://netpbm.sourceforge.net/
add_project(netpbm GROUPS "BRLCAD")

# libjpeg-turbo - JPEG image codec
# https://github.com/libjpeg-turbo/libjpeg-turbo
add_project(jpeg GROUPS "APPLESEED;BRLCAD;GDAL")

# libpng - Portable Network Graphics image file support
# http://www.libpng.org/pub/png/libpng.html
add_project(png GROUPS "APPLESEED;BRLCAD;TCL")

# struetype - bounded font parsing and rasterization
# https://github.com/BRL-CAD/struetype
add_project(struetype GROUPS "APPLESEED;BRLCAD")

# libtiff - Tag Image File Format (TIFF) support
# https://libtiff.gitlab.io/libtiff/
# https://gitlab.com/libtiff/libtiff
add_project(tiff GROUPS "APPLESEED;BRLCAD;GDAL")

# Imath - math types shared by the image and shading libraries
# https://github.com/AcademySoftwareFoundation/Imath
add_project(imath GROUPS "APPLESEED;BRLCAD")

# OpenEXR - EXR image storage format
# https://openexr.com/
# https://github.com/AcademySoftwareFoundation/openexr
add_project(openexr GROUPS "APPLESEED;BRLCAD")

# OpenColorIO - color management
# https://opencolorio.org
# https://github.com/AcademySoftwareFoundation/OpenColorIO
# Note - the VFX Reference Platform (https://vfxplatform.com/)
# is a useful reference for what versions to expect elements
# of the rendering pipeline software stack to use/require
add_project(opencolorio GROUPS "APPLESEED")

# robin-map - hash containers required by OpenImageIO
# https://github.com/BRL-CAD/robin-map
add_project(robin-map GROUPS "APPLESEED")

# oneTBB - Threading Building Blocks
# https://github.com/oneapi-src/oneTBB
add_project(onetbb GROUPS "APPLESEED;OSPRAY;BRLCAD")

# pugixml - a light-weight C++ XML processing library
# https://pugixml.org/
add_project(pugixml GROUPS "BRLCAD;APPLESEED")

# OpenImageIO - reading and writing images, aimed at VFX studios
# https://github.com/OpenImageIO/oiio
add_project(openimageio GROUPS "APPLESEED")

# ncurses - text-based user interfaces library
# https://invisible-island.net/ncurses/
add_project(ncurses GROUPS "OSPRAY")

# Lightning Memory-Mapped Database
# https://github.com/LMDB/lmdb
add_project(lmdb GROUPS "BRLCAD")

# Eigen - linear algebra library
# https://eigen.tuxfamily.org
add_project(eigen GROUPS "BRLCAD;APPLESEED")

# QuadriFlow - optional local source for quad remeshing
add_project(quadriflow GROUPS "BRLCAD")

# Metriko - optional local source for quad layouts and NURBS charts
add_project(metriko GROUPS "BRLCAD")

# rkcommon -  C++ infrastructure and CMake utilities
# https://github.com/ospray/rkcommon
add_project(rkcommon GROUPS "OSPRAY")

# ISPC - Implicit SPMD Program Compiler
# https://ispc.github.io
# https://github.com/ispc/ispc
add_project(ispc GROUPS "OSPRAY")

# STEPcode - support for reading and writing STEP files
# https://github.com/stepcode/stepcode
add_project(stepcode GROUPS "BRLCAD")

# SQLITE3 - embeddable database
# https://www.sqlite.org
add_project(sqlite3 GROUPS "GDAL")

# PROJ - generic coordinate transformation
# https://proj.org
add_project(proj GROUPS "GDAL")

# GDAL -  translator library for raster and vector geospatial data formats
# https://gdal.org
add_project(gdal GROUPS "GDAL")

# OpenVDB - storage and manipulation of sparse volumetric data discretized on
# three-dimensional grids
# https://github.com/AcademySoftwareFoundation/openvdb
add_project(openvdb GROUPS "BRLCAD")

# tinygltf - tiny glTF library(loader/saver)
# https://github.com/syoyo/tinygltf
add_project(tinygltf GROUPS "BRLCAD")

# Open Asset Import Library - library for supporting I/O for a number of
# Geometry file formats
# https://github.com/assimp/assimp
add_project(assetimport GROUPS "BRLCAD")

# OpenCV - Open Source Computer Vision Library
# http://opencv.org
add_project(opencv GROUPS "BRLCAD")

# Clipper2 - A Polygon Clipping and Offsetting library
# https://github.com/AngusJohnson/Clipper2
add_project(clipper2 GROUPS "BRLCAD")

# Adaptagrams - graph layout and connector routing libraries
# https://github.com/mjwybrow/adaptagrams
add_project(adaptagrams GROUPS BRLCAD)

# GeometricTools - a collection of geometry algorithms.
# https://github.com/davideberly/GeometricTools
add_project(gte GROUPS "BRLCAD")

# Adaptive Multigrid Solvers - Poisson Surface Reconstruction code.
# https://github.com/mkazhdan/PoissonRecon
add_project(poissonrecon GROUPS "BRLCAD")

# mmesh - mesh decimation and processing library.
# https://github.com/BRL-CAD/mmesh
add_project(mmesh GROUPS "BRLCAD")

# Manifold Library - used for performing boolean ops on meshes
# https://github.com/elalish/manifold
add_project(manifold GROUPS "BRLCAD")

# openNURBS - Non-Uniform Rational BSpline library
# https://github.com/mcneel/opennurbs
add_project(opennurbs GROUPS "BRLCAD")

# OSMesa - Off Screen Mesa Rendering Library
# https://github.com/starseeker/osmesa
add_project(osmesa GROUPS "BRLCAD")

# Obol - optional local source for scene graph rendering
add_project(obol GROUPS "BRLCAD")

# litehtml - HTML layout engine
# https://github.com/litehtml/litehtml
add_project(litehtml GROUPS "BRLCAD")

# Bullet3 - collision detection/multi-physics simulation library
# https://github.com/bulletphysics/bullet3
add_project(bullet GROUPS "BRLCAD")

# Open Shading Language (OSL) - language for programmable shading
# https://github.com/AcademySoftwareFoundation/OpenShadingLanguage
#
# TODO - need to check if https://github.com/lexxmark/winflexbison will
# work for Windows for OSL's usage of flex/bison...
add_project(osl GROUPS "APPLESEED")

# Embree raytracing kernel
# https://github.com/embree/embree
add_project(embree GROUPS "APPLESEED;OSPRAY")

# TCL - scripting language.  For Tcl/Tk builds we want
# static lib building on so we get the stub libraries.
# https://www.tcl.tk
add_project(tcl GROUPS "TCL")
add_project(tk GROUPS "TCL")
add_project(itk GROUPS "TCL")
add_project(iwidgets GROUPS "TCL")
add_project(tktable GROUPS "TCL")
add_project(togl GROUPS "TCL")

# Qt - cross-platform user interface/application development toolkit
# https://download.qt.io/archive/qt
add_project(qt GROUPS "QT")

# Happly - PLY input used by Appleseed
# https://github.com/BRL-CAD/happly
add_project(happly GROUPS "APPLESEED")

# Appleseed - global illumination rendering engine
# https://github.com/appleseedhq/appleseed
add_project(appleseed GROUPS "APPLESEED")

# Open Image Denoise - AI denoiser used by OSPRay's denoiser module
# https://github.com/RenderKit/oidn
add_project(oidn GROUPS "OSPRAY")

# OSPRay - ray tracing engine
# https://github.com/ospray/OSPRay
add_project(ospray GROUPS "OSPRAY")


###############################################################################
# Files needed to compile consumers remain available in the complete bext
# install tree, but are not part of downstream runtime packages.
###############################################################################
bext_package_group(
  NAME development_headers
  CATEGORY DEVELOPMENT
  PATTERNS "^include/")
bext_package_group(
  NAME development_libraries
  CATEGORY DEVELOPMENT
  PATTERNS "^lib/.*[.](a|lib)$")
bext_package_group(
  NAME development_metadata
  CATEGORY DEVELOPMENT
  PATTERNS
    "(^|/)(cmake|pkgconfig)/"
    "^lib/.*-config$"
    "^lib/.*[.]la$")


###############################################################################
# Finalize the bundled output after all external projects have installed.
# BRL-CAD can then consume the manifest without repeating file classification
# during every configure pass.
###############################################################################
get_property(BEXT_STRCLEAR_EXECUTABLE GLOBAL PROPERTY BEXT_STRCLEAR_EXECUTABLE)
get_property(BEXT_PLIEF_EXECUTABLE GLOBAL PROPERTY BEXT_PLIEF_EXECUTABLE)

configure_file("${CMAKE_SOURCE_DIR}/CMake/RefreshSpdx.cmake"
  "${CMAKE_NOBUNDLE_INSTALL_PREFIX}/share/bext/RefreshSpdx.cmake" COPYONLY)
file(MAKE_DIRECTORY "${CMAKE_NOBUNDLE_INSTALL_PREFIX}/share/doc/legal")
configure_file("${CMAKE_SOURCE_DIR}/CMake/licenses/bext-supply-chain-public-domain.txt"
  "${CMAKE_NOBUNDLE_INSTALL_PREFIX}/share/doc/legal/bext-supply-chain-public-domain.txt" COPYONLY)
configure_file("${CMAKE_SOURCE_DIR}/CMake/licenses/nlohmann-json.txt"
  "${CMAKE_NOBUNDLE_INSTALL_PREFIX}/share/doc/legal/nlohmann-json.txt" COPYONLY)

# Prebuilt consumers need the matching generators and policy fragments without
# checking out another copy of the dependency sources.
set(BEXT_SBOM_TOOLS_ROOT "${CMAKE_NOBUNDLE_INSTALL_PREFIX}/share/bext/supply-chain")
file(GLOB BEXT_SBOM_ALIAS_FILES RELATIVE "${CMAKE_SOURCE_DIR}" CONFIGURE_DEPENDS
  "${CMAKE_SOURCE_DIR}/*/SbomScanAliases.json")
set(BEXT_SBOM_TOOL_FILES
  CMake/WriteCycloneDx.cmake CMake/BextCycloneDx.cmake CMake/BextSbomJson.cmake
  CMake/BextComponentManifest.schema.json CMake/SbomScanProfiles.json
  ${BEXT_SBOM_ALIAS_FILES})
file(REMOVE_RECURSE "${BEXT_SBOM_TOOLS_ROOT}")
foreach(tool_file IN LISTS BEXT_SBOM_TOOL_FILES)
  configure_file("${CMAKE_SOURCE_DIR}/${tool_file}" "${BEXT_SBOM_TOOLS_ROOT}/${tool_file}" COPYONLY)
endforeach()

set(BEXT_INSTALL_MANIFEST "${CMAKE_INSTALL_PREFIX}/bext-install-manifest.json")
set(BEXT_INSTALL_EXCLUDE_MANIFEST "${CMAKE_INSTALL_PREFIX}/bext-install-exclude-manifest.json")
set(BEXT_PACKAGE_GROUPS_FILE "${CMAKE_BINARY_DIR}/CMakeFiles/bext-package-groups.cmake")
bext_write_package_groups("${BEXT_PACKAGE_GROUPS_FILE}")
set(BEXT_COMPONENT_MANIFEST "${CMAKE_INSTALL_PREFIX}/bext-component-manifest.json")
set(BEXT_BUILD_COMPONENT_MANIFEST "${CMAKE_INSTALL_PREFIX}/bext-build-component-manifest.json")
set(BEXT_NOINSTALL_MANIFEST "${CMAKE_INSTALL_PREFIX}/bext-noinstall-manifest.json")
set(BEXT_PACKAGE_COMPONENT_MANIFEST "${CMAKE_INSTALL_PREFIX}/bext-package-component-manifest.json")
set(BEXT_PACKAGE_SBOM_DIR "${CMAKE_BINARY_DIR}-package-sbom")
set(BEXT_EMPTY_VEX_EVIDENCE "${CMAKE_BINARY_DIR}/CMakeFiles/bext-empty-vex-evidence.json")
file(WRITE "${BEXT_EMPTY_VEX_EVIDENCE}" "{\"schemaVersion\":1,\"components\":[]}")
set(BEXT_SBOM_OUTPUT "${CMAKE_BINARY_DIR}/bext.spdx.json")
set(BEXT_CYCLONEDX_OUTPUT "${CMAKE_BINARY_DIR}/bext.cdx.json")
set(BEXT_COMPONENT_OWNERSHIP_RULES_FILE "${CMAKE_BINARY_DIR}/CMakeFiles/bext-component-ownership-rules.txt")
set(BEXT_ACTIVE_COMPONENTS_FILE "${CMAKE_BINARY_DIR}/CMakeFiles/bext-active-components.txt")
set(BEXT_SBOM_SELECTORS_FILE "${CMAKE_BINARY_DIR}/CMakeFiles/bext-sbom-selectors.cmake")
include(CMake/BextWindowsRuntime.cmake)
bext_configure_windows_runtime()
set(BEXT_RUNTIME_FINALIZE_COMMANDS)
set(BEXT_RUNTIME_CHECK_COMMANDS)
if(WIN32)
  set(BEXT_RUNTIME_FINALIZE_COMMANDS
    COMMAND ${CMAKE_COMMAND}
      -DBEXT_SOURCE_DIR=${CMAKE_SOURCE_DIR}
      -DBEXT_SBOM_OUTPUT=${BEXT_SBOM_OUTPUT}
      -DBEXT_CYCLONEDX_OUTPUT=${BEXT_CYCLONEDX_OUTPUT}
      -DBEXT_SBOM_ALLOW_DIRTY=${BEXT_SBOM_ALLOW_DIRTY}
      -DBEXT_WINDOWS_RUNTIME_CONFIG=${BEXT_WINDOWS_RUNTIME_CONFIG}
      -DBEXT_WINDOWS_RUNTIME_INVENTORY=${BEXT_WINDOWS_RUNTIME_INVENTORY}
      -DBEXT_PACKAGE_COMPONENT_MANIFEST=${BEXT_PACKAGE_COMPONENT_MANIFEST}
      "-DQT_ADDITIONAL_MODULES=${QT_ADDITIONAL_MODULES}"
      -P ${CMAKE_SOURCE_DIR}/CMake/GenerateSbom.cmake)
  set(BEXT_RUNTIME_CHECK_COMMANDS
    COMMAND "${Python3_EXECUTABLE}" "${CMAKE_SOURCE_DIR}/CMake/CheckWindowsRuntime.py"
      --manifest "${BEXT_PACKAGE_COMPONENT_MANIFEST}" --root "${CMAKE_INSTALL_PREFIX}"
      --load-tester "$<TARGET_FILE:lltest>" --bin-dir "${BIN_DIR}")
endif()
get_property(BEXT_COMPONENT_OWNERSHIP_RULES GLOBAL PROPERTY BEXT_COMPONENT_OWNERSHIP_RULES)
list(REMOVE_DUPLICATES BEXT_COMPONENT_OWNERSHIP_RULES)
list(SORT BEXT_COMPONENT_OWNERSHIP_RULES)
string(REPLACE ";" "\n" BEXT_COMPONENT_OWNERSHIP_RULES_TEXT "${BEXT_COMPONENT_OWNERSHIP_RULES}")
file(WRITE "${BEXT_COMPONENT_OWNERSHIP_RULES_FILE}" "${BEXT_COMPONENT_OWNERSHIP_RULES_TEXT}\n")
get_property(BEXT_ACTIVE_COMPONENTS GLOBAL PROPERTY BEXT_SUMMARY_LOCAL_PROJECTS)
list(REMOVE_DUPLICATES BEXT_ACTIVE_COMPONENTS)
list(SORT BEXT_ACTIVE_COMPONENTS)
string(REPLACE ";" "\n" BEXT_ACTIVE_COMPONENTS_TEXT "${BEXT_ACTIVE_COMPONENTS}")
file(WRITE "${BEXT_ACTIVE_COMPONENTS_FILE}" "${BEXT_ACTIVE_COMPONENTS_TEXT}\n")
bext_write_sbom_selectors("${BEXT_SBOM_SELECTORS_FILE}")
set(BEXT_VEX_REGISTRY "${CMAKE_BINARY_DIR}/CMakeFiles/bext-vex/registry.json")
set(BEXT_VEX_PROOF "${CMAKE_BINARY_DIR}/CMakeFiles/bext-vex/finalization.json")
bext_configure_vex("${BEXT_VEX_REGISTRY}")
set(BEXT_FINALIZE_SCRIPT "${CMAKE_SOURCE_DIR}/CMake/FinalizeInstall.cmake")
set(BEXT_FINALIZE_ALL ALL)
if (BEXT_DISCARD_WORK)
  set(BEXT_FINALIZE_ALL)
endif ()
bext_finalize_install_targets(BEXT_FINALIZE_INSTALL_TARGETS)
# The manifest tools use std::thread, which needs an explicit threads
# library on some platforms (e.g. FreeBSD).
find_package(Threads REQUIRED)
add_executable(bext_fingerprint CMake/BextFingerprint.cpp)
target_link_libraries(bext_fingerprint PRIVATE Threads::Threads)
add_executable(bext_ownership CMake/BextOwnership.cpp)
target_link_libraries(bext_ownership PRIVATE Threads::Threads)
include(CMake/BextSupplyChain.cmake)
bext_add_supply_chain_tool()
add_custom_target(qt_attribution_refresh
  COMMAND "$<TARGET_FILE:bext_supply_chain>" qt-attributions
    --package-dir "${CMAKE_SOURCE_DIR}/qt"
  DEPENDS bext_supply_chain
  USES_TERMINAL VERBATIM)
add_executable(bext_supply_chain_fixture EXCLUDE_FROM_ALL
  CMake/tests/SupplyChainToolFixture.cpp)
add_custom_target(bext_finalize ${BEXT_FINALIZE_ALL}
  COMMAND "${CMAKE_COMMAND}" -E copy_if_different
    "$<TARGET_FILE:bext_supply_chain>"
    "${CMAKE_NOBUNDLE_INSTALL_PREFIX}/bin/$<TARGET_FILE_NAME:bext_supply_chain>"
  COMMAND "$<TARGET_FILE:bext_supply_chain>" vex-capture
    --before-finalize "${BEXT_VEX_REGISTRY}"
    --install-root "${CMAKE_BUNDLE_INSTALL_PREFIX}" --output "${BEXT_VEX_PROOF}"
    --previous-evidence "${CMAKE_INSTALL_PREFIX}/bext-vex-evidence.json"
    --previous-vex "${CMAKE_INSTALL_PREFIX}/bext.openvex.json"
  COMMAND ${CMAKE_COMMAND}
    -DBEXT_INSTALL_ROOT=${CMAKE_BUNDLE_INSTALL_PREFIX}
    -DBEXT_MANIFEST=${BEXT_INSTALL_MANIFEST}
    -DBEXT_INSTALL_EXCLUDE_MANIFEST=${BEXT_INSTALL_EXCLUDE_MANIFEST}
    -DBEXT_PACKAGE_GROUPS_FILE=${BEXT_PACKAGE_GROUPS_FILE}
    -DBEXT_PACKAGE_PROFILE=${BEXT_PACKAGE_PROFILE}
    -DBEXT_PACKAGE_LICENSE_POLICY=${BEXT_PACKAGE_LICENSE_POLICY}
    -DBEXT_PACKAGE_FILTER_LARGE_UNUSED=${BEXT_PACKAGE_FILTER_LARGE_UNUSED}
    -DBEXT_PACKAGE_LARGE_FILE_THRESHOLD_MB=${BEXT_PACKAGE_LARGE_FILE_THRESHOLD_MB}
    -DBEXT_COMPONENT_MANIFEST=${BEXT_COMPONENT_MANIFEST}
    -DBEXT_BUILD_COMPONENT_MANIFEST=${BEXT_BUILD_COMPONENT_MANIFEST}
    -DBEXT_COMPONENT_OWNERSHIP_RULES=${BEXT_COMPONENT_OWNERSHIP_RULES_FILE}
    -DBEXT_ACTIVE_COMPONENTS=${BEXT_ACTIVE_COMPONENTS_FILE}
    -DBEXT_SBOM_SELECTORS=${BEXT_SBOM_SELECTORS_FILE}
    -DBEXT_SBOM=${BEXT_SBOM_OUTPUT}
    -DBEXT_SOURCE_ROOT=${CMAKE_SOURCE_DIR}
    -DBEXT_BINARY_ROOT=${CMAKE_BINARY_DIR}
    -DBEXT_NOINSTALL_ROOT=${CMAKE_NOBUNDLE_INSTALL_PREFIX}
    -DBEXT_FINGERPRINT=$<TARGET_FILE:bext_fingerprint>
    -DBEXT_OWNERSHIP=$<TARGET_FILE:bext_ownership>
    -DBEXT_STRCLEAR=${BEXT_STRCLEAR_EXECUTABLE}
    -DBEXT_PLIEF=${BEXT_PLIEF_EXECUTABLE}
    -DBEXT_SYSTEM_NAME=${CMAKE_SYSTEM_NAME}
    -DBEXT_WINDOWS_RUNTIME_CONFIG=${BEXT_WINDOWS_RUNTIME_CONFIG}
    -DBIN_DIR=${BIN_DIR}
    -DLIB_DIR=${LIB_DIR}
    -P ${BEXT_FINALIZE_SCRIPT}
  COMMAND ${CMAKE_COMMAND}
    -DBEXT_INSTALL_ROOT=${CMAKE_BUNDLE_INSTALL_PREFIX}
    -DBEXT_NOINSTALL_ROOT=${CMAKE_NOBUNDLE_INSTALL_PREFIX}
    -DBEXT_BINARY_ROOT=${CMAKE_BINARY_DIR}
    -DBEXT_ACTIVE_COMPONENTS=${BEXT_ACTIVE_COMPONENTS_FILE}
    -DBEXT_BUILD_COMPONENT_MANIFEST=${BEXT_BUILD_COMPONENT_MANIFEST}
    -DBEXT_NOINSTALL_MANIFEST=${BEXT_NOINSTALL_MANIFEST}
    -DBEXT_WINDOWS_RUNTIME_INVENTORY=${BEXT_WINDOWS_RUNTIME_INVENTORY}
    -DBEXT_PACKAGE_COMPONENT_MANIFEST=${BEXT_PACKAGE_COMPONENT_MANIFEST}
    -DBEXT_SYSTEM_NAME=${CMAKE_SYSTEM_NAME}
    -P ${CMAKE_SOURCE_DIR}/CMake/FinalizePackage.cmake
  ${BEXT_RUNTIME_FINALIZE_COMMANDS}
  COMMAND ${CMAKE_COMMAND}
    -DBEXT_BINARY_ROOT=${CMAKE_BINARY_DIR}
    -DBEXT_MANIFEST=${BEXT_INSTALL_MANIFEST}
    -DBEXT_INSTALL_EXCLUDE_MANIFEST=${BEXT_INSTALL_EXCLUDE_MANIFEST}
    -DBEXT_COMPONENT_MANIFEST=${BEXT_COMPONENT_MANIFEST}
    -DBEXT_NOINSTALL_MANIFEST=${BEXT_NOINSTALL_MANIFEST}
    -DBEXT_PACKAGE_COMPONENT_MANIFEST=${BEXT_PACKAGE_COMPONENT_MANIFEST}
    -DBEXT_SBOM=${BEXT_SBOM_OUTPUT}
    -P ${CMAKE_SOURCE_DIR}/CMake/FinalizeContentStamp.cmake
  ${BEXT_RUNTIME_CHECK_COMMANDS}
  COMMAND "$<TARGET_FILE:bext_supply_chain>" vex-generate
    --sbom "${BEXT_SBOM_OUTPUT}" --manifest "${BEXT_COMPONENT_MANIFEST}"
    --install-root "${CMAKE_BUNDLE_INSTALL_PREFIX}"
    --registry "${BEXT_VEX_REGISTRY}" --proof "${BEXT_VEX_PROOF}"
    --output-dir "${CMAKE_INSTALL_PREFIX}" --aliases "${CMAKE_SOURCE_DIR}"
  COMMAND "${CMAKE_COMMAND}" -E copy_if_different
    "${BEXT_SBOM_OUTPUT}" "${BEXT_CYCLONEDX_OUTPUT}"
    "${CMAKE_BINARY_DIR}/bext-content-stamp" "${CMAKE_INSTALL_PREFIX}"
  COMMAND "${CMAKE_COMMAND}" -E remove_directory "${BEXT_PACKAGE_SBOM_DIR}"
  COMMAND "$<TARGET_FILE:bext_supply_chain>" vex-generate
    --sbom "${BEXT_SBOM_OUTPUT}" --manifest "${BEXT_PACKAGE_COMPONENT_MANIFEST}"
    --install-root "${CMAKE_INSTALL_PREFIX}"
    --import-evidence "${BEXT_EMPTY_VEX_EVIDENCE}"
    --output-dir "${BEXT_PACKAGE_SBOM_DIR}" --aliases "${CMAKE_SOURCE_DIR}"
    --product bext-package
  COMMAND "${CMAKE_COMMAND}" -E copy_directory
    "${BEXT_PACKAGE_SBOM_DIR}" "${CMAKE_INSTALL_PREFIX}"
  COMMAND "${CMAKE_COMMAND}" -E remove_directory "${BEXT_PACKAGE_SBOM_DIR}"
  DEPENDS ${BEXT_FINALIZE_INSTALL_TARGETS} bext_fingerprint bext_ownership bext_supply_chain
  USES_TERMINAL
  VERBATIM
)
get_property(BEXT_VEX_TARGETS GLOBAL PROPERTY BEXT_VEX_TARGETS)
if(BEXT_VEX_TARGETS)
  add_dependencies(bext_finalize ${BEXT_VEX_TARGETS})
endif()
add_custom_target(vex_scan
    COMMAND "$<TARGET_FILE:bext_supply_chain>" vex-scan
      --input "${CMAKE_INSTALL_PREFIX}/bext.build.spdx.json"
      --vex "${CMAKE_INSTALL_PREFIX}/bext.openvex.json"
      --output-dir "${CMAKE_BINARY_DIR}/bext-vex-scans" --cmake "${CMAKE_COMMAND}"
    DEPENDS bext_finalize
    VERBATIM)
get_property(BEXT_INSTALL_FIXUP_TARGETS GLOBAL PROPERTY BEXT_INSTALL_FIXUP_TARGETS)
foreach(fixup IN LISTS BEXT_INSTALL_FIXUP_TARGETS)
  if (TARGET ${fixup})
    add_dependencies(bext_finalize ${fixup})
  endif ()
endforeach()


###############################################################################
# Teach the built-in clean target how to reset generated ExternalProject state
# while preserving the top-level configure metadata and install trees.
###############################################################################
register_external_project_clean_targets()
bext_check_external_project_path_viability()
bext_configure_release_build()


###############################################################################
# Generate the dependency graph from the existing build metadata.  The DOT file
# is always emitted during the normal build, and rendered forms are generated
# too when Graphviz's dot tool is available.
###############################################################################
find_program(GRAPHVIZ_DOT_EXECUTABLE dot)
set(BEXT_GRAPH_OUTPUTS
  "${CMAKE_BINARY_DIR}/bext.dot"
  "${CMAKE_BINARY_DIR}/bext.svg"
)
if (GRAPHVIZ_DOT_EXECUTABLE)
  list(APPEND BEXT_GRAPH_OUTPUTS
    "${CMAKE_BINARY_DIR}/bext.png"
    "${CMAKE_BINARY_DIR}/bext.pdf"
  )
endif ()

set(BEXT_GRAPH_DEPENDS
  "${CMAKE_SOURCE_DIR}/CMake/GenerateDepsGraph.cmake"
  "${CMAKE_SOURCE_DIR}/CMakeLists.txt"
  "${CMAKE_SOURCE_DIR}/.gitmodules"
)
foreach(graph_input ${BEXT_GRAPH_PROJECT_FILES})
  list(APPEND BEXT_GRAPH_DEPENDS "${CMAKE_SOURCE_DIR}/${graph_input}")
endforeach()

add_custom_command(
  OUTPUT ${BEXT_GRAPH_OUTPUTS}
  COMMAND ${CMAKE_COMMAND}
    -DBEXT_SOURCE_DIR=${CMAKE_SOURCE_DIR}
    -DBEXT_BINARY_DIR=${CMAKE_BINARY_DIR}
    -DGRAPHVIZ_DOT_EXECUTABLE=${GRAPHVIZ_DOT_EXECUTABLE}
    -DBEXT_RENDER_png=$<BOOL:${GRAPHVIZ_DOT_EXECUTABLE}>
    -DBEXT_RENDER_pdf=$<BOOL:${GRAPHVIZ_DOT_EXECUTABLE}>
    -P ${CMAKE_SOURCE_DIR}/CMake/GenerateDepsGraph.cmake
  DEPENDS ${BEXT_GRAPH_DEPENDS}
  VERBATIM
)

add_custom_target(deps_graph ALL DEPENDS ${BEXT_GRAPH_OUTPUTS})

# Validate the derived dependency inventory and ensure the checked-in reference
# table matches it.  Updating documentation is explicit because normal builds
# must not modify the source tree.
add_custom_target(check_dependency_metadata
  COMMAND ${CMAKE_COMMAND}
    -DBEXT_SOURCE_DIR=${CMAKE_SOURCE_DIR}
    -DBEXT_DOC_MODE=CHECK
    -P ${CMAKE_SOURCE_DIR}/CMake/GenerateDependencyDocs.cmake
  VERBATIM
)
add_custom_target(update_dependency_docs
  COMMAND ${CMAKE_COMMAND}
    -DBEXT_SOURCE_DIR=${CMAKE_SOURCE_DIR}
    -DBEXT_DOC_MODE=WRITE
    -P ${CMAKE_SOURCE_DIR}/CMake/GenerateDependencyDocs.cmake
  VERBATIM
)
add_custom_target(check_staged_dependency_metadata
  COMMAND ${CMAKE_COMMAND}
    -DBEXT_SOURCE_DIR=${CMAKE_SOURCE_DIR}
    -DBEXT_INVENTORY_MODE=INDEX
    -DBEXT_DOC_MODE=CHECK
    -P ${CMAKE_SOURCE_DIR}/CMake/GenerateDependencyDocs.cmake
  VERBATIM
)
add_custom_target(update_staged_dependency_docs
  COMMAND ${CMAKE_COMMAND}
    -DBEXT_SOURCE_DIR=${CMAKE_SOURCE_DIR}
    -DBEXT_INVENTORY_MODE=INDEX
    -DBEXT_DOC_MODE=WRITE
    -P ${CMAKE_SOURCE_DIR}/CMake/GenerateDependencyDocs.cmake
  VERBATIM
)
add_custom_target(sbom_metadata_report
  COMMAND ${CMAKE_COMMAND}
    -DBEXT_SOURCE_DIR=${CMAKE_SOURCE_DIR}
    -DBEXT_REPORT_OUTPUT=${CMAKE_BINARY_DIR}/sbom-metadata-gaps.md
    -P ${CMAKE_SOURCE_DIR}/CMake/ReportSbomMetadata.cmake
  BYPRODUCTS "${CMAKE_BINARY_DIR}/sbom-metadata-gaps.md"
  VERBATIM
)
add_custom_target(sbom_copyright_candidates
  COMMAND ${CMAKE_COMMAND}
    -DBEXT_SOURCE_DIR=${CMAKE_SOURCE_DIR}
    -DBEXT_REPORT_OUTPUT=${CMAKE_BINARY_DIR}/sbom-copyright-candidates.md
    -P ${CMAKE_SOURCE_DIR}/CMake/ReportCopyrightCandidates.cmake
  BYPRODUCTS "${CMAKE_BINARY_DIR}/sbom-copyright-candidates.md"
  VERBATIM
)

# Logic for generating a Software Bill of Materials (SBOM)
# from committed bext repository information. Regenerate on each request:
# a new commit or gitlink pin can change HEAD without touching wrapper files.
add_custom_target(sbom
  COMMAND ${CMAKE_COMMAND}
    -DBEXT_SOURCE_DIR=${CMAKE_SOURCE_DIR}
    -DBEXT_SBOM_OUTPUT=${BEXT_SBOM_OUTPUT}
    -DBEXT_CYCLONEDX_OUTPUT=${BEXT_CYCLONEDX_OUTPUT}
    -DBEXT_SBOM_ALLOW_DIRTY=${BEXT_SBOM_ALLOW_DIRTY}
    -DBEXT_WINDOWS_RUNTIME_CONFIG=${BEXT_WINDOWS_RUNTIME_CONFIG}
    -DBEXT_WINDOWS_RUNTIME_INVENTORY=${BEXT_WINDOWS_RUNTIME_INVENTORY}
    -DBEXT_PACKAGE_COMPONENT_MANIFEST=${BEXT_PACKAGE_COMPONENT_MANIFEST}
    "-DQT_ADDITIONAL_MODULES=${QT_ADDITIONAL_MODULES}"
    -P ${CMAKE_SOURCE_DIR}/CMake/GenerateSbom.cmake
  COMMAND ${CMAKE_COMMAND}
    -DBEXT_SBOM_INPUT=${BEXT_SBOM_OUTPUT}
    -P ${CMAKE_SOURCE_DIR}/CMake/ValidateSbom.cmake
  DEPENDS
    ${CMAKE_SOURCE_DIR}/CMake/BextDependencyInventory.cmake
    ${CMAKE_SOURCE_DIR}/CMake/GenerateSbom.cmake
    ${CMAKE_SOURCE_DIR}/CMake/BextCycloneDx.cmake
    ${CMAKE_SOURCE_DIR}/CMake/BextSbomJson.cmake
    ${CMAKE_SOURCE_DIR}/CMakeLists.txt
    ${CMAKE_SOURCE_DIR}/.gitmodules
    ${BEXT_GRAPH_DEPENDS}
  BYPRODUCTS "${BEXT_SBOM_OUTPUT}" "${BEXT_CYCLONEDX_OUTPUT}"
  VERBATIM
)
# Release patch steps may intentionally modify submodule worktrees.  Capture
# and validate the committed source inventory before the release driver starts.
if(BEXT_DISCARD_WORK)
  add_dependencies(bext_release sbom)
endif()
add_dependencies(bext_finalize sbom)

find_program(BEXT_RENOVATE_EXECUTABLE NAMES renovate renovate.cmd)
set(BEXT_RENOVATE_COMMAND renovate)
if(BEXT_RENOVATE_EXECUTABLE)
  set(BEXT_RENOVATE_COMMAND "${BEXT_RENOVATE_EXECUTABLE}")
endif()
set(BEXT_UPDATE_REPORT_COMPONENTS "" CACHE STRING "Limit manual release lookups to these dependencies")
set(BEXT_UPDATE_REPORT_GROUPS "" CACHE STRING "Limit manual update lookups to these consumer groups")
set(BEXT_UPDATE_LOOKUP_TIMEOUT "1800" CACHE STRING "Renovate lookup timeout in seconds")
set(BEXT_UPDATE_ANCESTRY_TIMEOUT "300" CACHE STRING "Timeout per Git ancestry command in seconds")
set(BEXT_UPDATE_REPORT_ARGS --lookup-timeout "${BEXT_UPDATE_LOOKUP_TIMEOUT}"
  --ancestry-timeout "${BEXT_UPDATE_ANCESTRY_TIMEOUT}")
foreach(component IN LISTS BEXT_UPDATE_REPORT_COMPONENTS)
  list(APPEND BEXT_UPDATE_REPORT_ARGS --only "${component}")
endforeach()
foreach(group IN LISTS BEXT_UPDATE_REPORT_GROUPS)
  list(APPEND BEXT_UPDATE_REPORT_ARGS --group "${group}")
endforeach()
add_custom_target(dependency_update_inputs
    COMMAND "$<TARGET_FILE:bext_supply_chain>" dependency-updates
      --sbom "${BEXT_SBOM_OUTPUT}" --source-root "${CMAKE_SOURCE_DIR}"
      --output-dir "${CMAKE_BINARY_DIR}/dependency-updates" --generate-only
      ${BEXT_UPDATE_REPORT_ARGS}
    DEPENDS sbom
    VERBATIM)
add_custom_target(dependency_update_report
    COMMAND "$<TARGET_FILE:bext_supply_chain>" dependency-updates
      --sbom "${BEXT_SBOM_OUTPUT}" --source-root "${CMAKE_SOURCE_DIR}"
      --output-dir "${CMAKE_BINARY_DIR}/dependency-updates"
      --renovate "${BEXT_RENOVATE_COMMAND}" --cmake "${CMAKE_COMMAND}" ${BEXT_UPDATE_REPORT_ARGS}
    DEPENDS sbom
    USES_TERMINAL VERBATIM)
find_program(BEXT_SPDX_VALIDATOR NAMES pyspdxtools)
if(BEXT_SPDX_VALIDATOR)
  add_custom_command(TARGET sbom POST_BUILD
    COMMAND "${BEXT_SPDX_VALIDATOR}" --infile "${BEXT_SBOM_OUTPUT}" --version SPDX-2.3
    VERBATIM
  )
endif()
add_custom_target(supply_chain_check
  DEPENDS check_dependency_metadata sbom sbom_metadata_report
)
add_custom_target(sbom_scan_inputs DEPENDS sbom bext_supply_chain)
add_custom_target(sbom_validate
  COMMAND "$<TARGET_FILE:bext_supply_chain>" sbom-validate
    --spdx "${BEXT_SBOM_OUTPUT}" --cyclonedx "${BEXT_CYCLONEDX_OUTPUT}"
  DEPENDS sbom bext_supply_chain
  VERBATIM
)
foreach(format spdx cdx)
  add_custom_command(TARGET sbom_scan_inputs POST_BUILD
    COMMAND "$<TARGET_FILE:bext_supply_chain>" sbom-project
      --input "${CMAKE_BINARY_DIR}/bext.${format}.json"
      --output "${CMAKE_BINARY_DIR}/bext.conan.${format}.json"
      --report "${CMAKE_BINARY_DIR}/bext.conan.${format}.coverage.json"
      --aliases "${CMAKE_SOURCE_DIR}"
    BYPRODUCTS
      "${CMAKE_BINARY_DIR}/bext.conan.${format}.json"
      "${CMAKE_BINARY_DIR}/bext.conan.${format}.coverage.json"
    VERBATIM
  )
endforeach()
add_custom_target(sbom_regress
  COMMAND ${CMAKE_COMMAND}
    -DBEXT_SOURCE_DIR=${CMAKE_SOURCE_DIR}
    -DBEXT_SBOM_OUTPUT=${CMAKE_BINARY_DIR}/bext-test.spdx.json
    -DBEXT_CYCLONEDX_OUTPUT=${CMAKE_BINARY_DIR}/bext-test.cdx.json
    -P ${CMAKE_SOURCE_DIR}/CMake/TestSbom.cmake
  VERBATIM
)
add_custom_target(license_notice_regress
  COMMAND ${CMAKE_COMMAND}
    -DBEXT_SOURCE_DIR=${CMAKE_SOURCE_DIR}
    -P ${CMAKE_SOURCE_DIR}/CMake/tests/TestLicenseNotice.cmake
  VERBATIM
)

###############################################################################
# Warn the user if the settings changed in a way the indicate there is a risk
# of now-disabled build products in the output directory
###############################################################################
if (EXISTS "${CMAKE_BUNDLE_INSTALL_PREFIX}" AND STALE_INSTALL_WARN)
  file(GLOB OFILES_BIN LIST_DIRECTORIES TRUE ${CMAKE_BUNDLE_INSTALL_PREFIX}/bin/* )
  file(GLOB OFILES_LIB LIST_DIRECTORIES TRUE ${CMAKE_BUNDLE_INSTALL_PREFIX}/lib/* )
  if (OFILES_BIN OR OFILES_LIB)
    message(WARNING "\nBuild settings have changed, but build outputs are already present in ${CMAKE_BUNDLE_INSTALL_PREFIX}.  Recommend clearing the directory to avoid unexpected files being present when using the build outputs to support compilation.\n")
  endif (OFILES_BIN OR OFILES_LIB)
endif (EXISTS "${CMAKE_BUNDLE_INSTALL_PREFIX}" AND STALE_INSTALL_WARN)

bext_print_configure_summary()

###############################################################################
# On Windows, if we get dlls built for the wrong configuration it can cause
# problems.  Define a utility target to check
###############################################################################
add_custom_target(dll_typecheck
  COMMAND ${CMAKE_COMMAND} -DCMAKE_BUILD_TYPE=\"$<CONFIG>\" -DDLL_DIR=\"${CMAKE_INSTALL_PREFIX}/install/bin\" -P ${CMAKE_SOURCE_DIR}/CMake/DllTypeCheck.cmake)

###############################################################################
# Check that Windows LoadLibrary call can succeed with our dll outputs
###############################################################################
if (WIN32)
  add_executable(lltest ${CMAKE_SOURCE_DIR}/CMake/LoadLibraryTest.cpp)
  add_dependencies(bext_finalize lltest)
  add_custom_target(dll_loadcheck
    COMMAND ${CMAKE_COMMAND} -DCMAKE_BUILD_TYPE=\"$<CONFIG>\" -DLEXEC=\"$<TARGET_FILE:lltest>\" -DDLL_DIR=\"${CMAKE_INSTALL_PREFIX}/install/bin\" -P ${CMAKE_SOURCE_DIR}/CMake/LoadLibraryCheck.cmake
    DEPENDS lltest
    )
endif (WIN32)

###############################################################################
# Report where we will be putting our output
###############################################################################
message(STATUS "Output directory: ${CMAKE_INSTALL_PREFIX}")

# Local Variables:
# tab-width: 8
# mode: cmake
# indent-tabs-mode: t
# End:
# ex: shiftwidth=2 tabstop=8
