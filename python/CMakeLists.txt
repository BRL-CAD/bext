if(NOT ENABLE_PYTHON)
  if(NOT Python3_Interpreter_FOUND)
    message(FATAL_ERROR "System Python selection did not provide an interpreter")
  endif()
  return()
endif()

set(PYTHON_PATCH_FILES "${CMAKE_CURRENT_SOURCE_DIR}/python_no_regen.patch")
git_submodule_init(cpython PCbuild/pythoncore.vcxproj
  PATCH_FILES ${PYTHON_PATCH_FILES}
  PATCH_COMMAND_VAR PYTHON_PATCH_COMMAND)
set(PYTHON_ZLIB_NG_SOURCE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../zlib-ng/zlib-ng")
git_submodule_init(../zlib-ng/zlib-ng zlib-ng.h.in)
RegisterDeps(PYTHON)

set(PYTHON_INSTALL_DIR "${CMAKE_NOBUNDLE_INSTALL_PREFIX}/python")

if(MSVC)
  if(PYTHON_MSBUILD_EXECUTABLE)
    set(python_msbuild "${PYTHON_MSBUILD_EXECUTABLE}")
  elseif(CMAKE_VS_MSBUILD_COMMAND)
    set(python_msbuild "${CMAKE_VS_MSBUILD_COMMAND}")
  else()
    find_program(python_msbuild NAMES MSBuild.exe
      HINTS ENV VSINSTALLDIR
      PATH_SUFFIXES MSBuild/Current/Bin
      NO_CACHE REQUIRED)
  endif()

  if(CMAKE_GENERATOR_PLATFORM STREQUAL "ARM64")
    message(FATAL_ERROR
      "The Windows ARM64 Python bootstrap needs a native build-host stage")
  elseif(CMAKE_SIZEOF_VOID_P EQUAL 8)
    set(PYTHON_MSBUILD_PLATFORM x64)
    set(PYTHON_BUILD_DIR amd64)
  else()
    set(PYTHON_MSBUILD_PLATFORM Win32)
    set(PYTHON_BUILD_DIR win32)
  endif()

  set(PYTHON_DLL "python315.dll")
  set(PYTHON_FOR_BUILD_SENTINEL "C:/bext-no-bootstrap-python/python.exe")
  set(PYTHON_MSBUILD_ARGS
    /t:Build /m /nologo /v:minimal /clp:summary
    /p:Configuration=Release
    /p:Platform=${PYTHON_MSBUILD_PLATFORM}
    /p:IncludeExternals=true
    /p:IncludeCTypes=false
    /p:IncludeSSL=false
    /p:IncludeTkinter=false
    /p:BextBootstrap=true
    /p:PythonForBuild=${PYTHON_FOR_BUILD_SENTINEL}
    /p:KillPython=false
    /p:UseJIT=false
    /p:zlibNgDir=${PYTHON_ZLIB_NG_SOURCE_DIR})
  ExternalProject_Add(PYTHON_BLD
    URL "${CMAKE_CURRENT_SOURCE_DIR}/cpython"
    PATCH_COMMAND ${PYTHON_PATCH_COMMAND}
    CONFIGURE_COMMAND ""
    BUILD_COMMAND "${python_msbuild}"
      <SOURCE_DIR>/PCbuild/_freeze_module.vcxproj ${PYTHON_MSBUILD_ARGS}
    COMMAND "${python_msbuild}"
      <SOURCE_DIR>/PCbuild/python.vcxproj ${PYTHON_MSBUILD_ARGS}
    COMMAND "${python_msbuild}"
      <SOURCE_DIR>/PCbuild/unicodedata.vcxproj ${PYTHON_MSBUILD_ARGS}
    INSTALL_COMMAND "${CMAKE_COMMAND}"
      -DSOURCE_DIR=<SOURCE_DIR>
      -DBUILD_DIR=${PYTHON_BUILD_DIR}
      -DINSTALL_DIR=${PYTHON_INSTALL_DIR}
      -DPYTHON_DLL=${PYTHON_DLL}
      -P "${CMAKE_CURRENT_SOURCE_DIR}/StagePython.cmake"
    BUILD_ALWAYS ${EXT_BUILD_ALWAYS} ${LOG_OPTS}
    LOG_BUILD ${EXT_BUILD_QUIET}
    LOG_INSTALL ${EXT_BUILD_QUIET}
    LOG_OUTPUT_ON_FAILURE ${EXT_BUILD_QUIET}
    STEP_TARGETS install)

  set(Python3_EXECUTABLE "${PYTHON_INSTALL_DIR}/python.exe"
    CACHE FILEPATH "Private Python interpreter" FORCE)
elseif(WIN32)
  message(FATAL_ERROR
    "The source-only Windows Python bootstrap currently requires MSVC")
else()
  find_program(PYTHON_MAKE_EXECUTABLE NAMES gmake make REQUIRED)
  ExternalProject_Add(PYTHON_BLD
    URL "${CMAKE_CURRENT_SOURCE_DIR}/cpython"
    CONFIGURE_COMMAND "${CMAKE_COMMAND}" -E env
      "CPPFLAGS=-I${CMAKE_BUNDLE_INSTALL_PREFIX}/${INCLUDE_DIR}"
      "LDFLAGS=-L${CMAKE_BUNDLE_INSTALL_PREFIX}/${LIB_DIR}"
      <SOURCE_DIR>/configure
      --prefix=${PYTHON_INSTALL_DIR}
      --without-ensurepip
    BUILD_COMMAND "${PYTHON_MAKE_EXECUTABLE}" -j${BEXT_BUILD_JOBS}
    INSTALL_COMMAND "${PYTHON_MAKE_EXECUTABLE}" install
    BUILD_ALWAYS ${EXT_BUILD_ALWAYS} ${LOG_OPTS}
    LOG_CONFIGURE ${EXT_BUILD_QUIET}
    LOG_BUILD ${EXT_BUILD_QUIET}
    LOG_INSTALL ${EXT_BUILD_QUIET}
    LOG_OUTPUT_ON_FAILURE ${EXT_BUILD_QUIET}
    STEP_TARGETS install)

  set(Python3_EXECUTABLE "${PYTHON_INSTALL_DIR}/bin/python3"
    CACHE FILEPATH "Private Python interpreter" FORCE)
endif()

TargetInstallDeps(PYTHON PYTHON_DEPENDS)

if(TARGET PATCH_BLD-install)
  ExternalProject_Add_StepDependencies(PYTHON_BLD patch PATCH_BLD-install)
endif()
