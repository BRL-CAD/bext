if(NOT ENABLE_PYTHON)
  return()
endif()

set(PYTHON_PATCH_FILES "${CMAKE_CURRENT_SOURCE_DIR}/python_no_regen.patch")
set(PYTHON_INPUT_FILES)
set(python_windows_cmake OFF)
if(MINGW OR (MSVC AND CMAKE_C_COMPILER_ID STREQUAL "IntelLLVM"))
  set(python_windows_cmake ON)
  list(APPEND PYTHON_PATCH_FILES "${CMAKE_CURRENT_SOURCE_DIR}/python_static_modules.patch")
  list(APPEND PYTHON_INPUT_FILES "${CMAKE_CURRENT_SOURCE_DIR}/windows/CMakeLists.txt")
endif()
if(MINGW)
  list(APPEND PYTHON_PATCH_FILES "${CMAKE_CURRENT_SOURCE_DIR}/python_mingw.patch")
  list(APPEND PYTHON_INPUT_FILES "${CMAKE_CURRENT_SOURCE_DIR}/mingw/CMakeLists.txt")
endif()
git_submodule_init(cpython PCbuild/pythoncore.vcxproj
  PATCH_FILES ${PYTHON_PATCH_FILES}
  INPUT_FILES ${PYTHON_INPUT_FILES}
  PATCH_COMMAND_VAR PYTHON_PATCH_COMMAND)
RegisterDeps(PYTHON)

set(python_probe "${CMAKE_COMMAND}" "-DPython3_EXECUTABLE=${Python3_EXECUTABLE}"
  -P "${CMAKE_CURRENT_SOURCE_DIR}/TestPythonIsolation.cmake")

if(WIN32)
  set(PYTHON_ZLIB_NG_SOURCE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../zlib-ng/zlib-ng")
  git_submodule_init(../zlib-ng/zlib-ng zlib-ng.h.in)
endif()

if(python_windows_cmake)
  set(python_toolchain_args)
  if(CMAKE_C_COMPILER_ID STREQUAL "IntelLLVM")
    list(APPEND python_toolchain_args
      -DCMAKE_PROJECT_INCLUDE_BEFORE:FILEPATH=${PROJECT_SOURCE_DIR}/CMake/WindowsIntelLLVM.cmake)
  endif()
  ExternalProject_Add(PYTHON_BLD
    URL "${CMAKE_CURRENT_SOURCE_DIR}/cpython"
    PATCH_COMMAND ${PYTHON_PATCH_COMMAND}
    CONFIGURE_COMMAND "${CMAKE_COMMAND}"
      -S "${CMAKE_CURRENT_SOURCE_DIR}/windows" -B <BINARY_DIR>
      -G "${CMAKE_GENERATOR}"
      -DCMAKE_MAKE_PROGRAM:FILEPATH=${CMAKE_MAKE_PROGRAM}
      -DCMAKE_C_COMPILER:FILEPATH=${CMAKE_C_COMPILER}
      -DCMAKE_BUILD_TYPE=Release
      ${python_toolchain_args}
      -DCPYTHON_SOURCE_DIR:PATH=<SOURCE_DIR>
      -DPYTHON_ZLIB_NG_SOURCE_DIR:PATH=${PYTHON_ZLIB_NG_SOURCE_DIR}
      -DCMAKE_INSTALL_PREFIX:PATH=${PYTHON_INSTALL_DIR}
    BUILD_COMMAND "${CMAKE_COMMAND}" --build <BINARY_DIR>
      --config Release --parallel ${BEXT_BUILD_JOBS}
    INSTALL_COMMAND "${CMAKE_COMMAND}" --install <BINARY_DIR> --config Release
    COMMAND ${python_probe}
    BUILD_ALWAYS ${EXT_BUILD_ALWAYS} ${LOG_OPTS}
    LOG_CONFIGURE ${EXT_BUILD_QUIET}
    LOG_BUILD ${EXT_BUILD_QUIET}
    LOG_INSTALL ${EXT_BUILD_QUIET}
    LOG_OUTPUT_ON_FAILURE ${EXT_BUILD_QUIET}
    STEP_TARGETS install)
elseif(MSVC)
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
  # Keep MSBuild on the exact MSVC tool installation selected by CMake.
  get_filename_component(python_compiler_dir "${CMAKE_C_COMPILER}" DIRECTORY)
  get_filename_component(python_compiler_name "${CMAKE_C_COMPILER}" NAME)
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
    /p:CLToolPath=${python_compiler_dir}
    /p:CLToolExe=${python_compiler_name}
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
    COMMAND ${python_probe}
    BUILD_ALWAYS ${EXT_BUILD_ALWAYS} ${LOG_OPTS}
    LOG_BUILD ${EXT_BUILD_QUIET}
    LOG_INSTALL ${EXT_BUILD_QUIET}
    LOG_OUTPUT_ON_FAILURE ${EXT_BUILD_QUIET}
    STEP_TARGETS install)

else()
  # Link both extension modules to the prefixed archive so the private
  # interpreter remains usable after the bundle is relocated or pruned.
  get_target_property(python_zlib ZLIB_BLD BEXT_STATIC_LIBRARY)
  ExternalProject_Add(PYTHON_BLD
    URL "${CMAKE_CURRENT_SOURCE_DIR}/cpython"
    PATCH_COMMAND ${PYTHON_PATCH_COMMAND}
    # The submodule's relative Git pointer is invalid in the copied sources.
    CONFIGURE_COMMAND "${CMAKE_COMMAND}" -E env
      "HAS_GIT=no-repository"
      "CC=${CMAKE_C_COMPILER}"
      "CXX=${CMAKE_CXX_COMPILER}"
      "ZLIB_CFLAGS=-I${CMAKE_BUNDLE_INSTALL_PREFIX}/${INCLUDE_DIR}"
      "ZLIB_LIBS=${python_zlib}"
      <SOURCE_DIR>/configure
      --prefix=${PYTHON_INSTALL_DIR}
      --disable-test-modules
      --without-ensurepip
    BUILD_COMMAND ${BEXT_MAKE_COMMAND} -j${BEXT_BUILD_JOBS}
    INSTALL_COMMAND ${BEXT_MAKE_COMMAND} install
    COMMAND ${python_probe}
    BUILD_ALWAYS ${EXT_BUILD_ALWAYS} ${LOG_OPTS}
    LOG_CONFIGURE ${EXT_BUILD_QUIET}
    LOG_BUILD ${EXT_BUILD_QUIET}
    LOG_INSTALL ${EXT_BUILD_QUIET}
    LOG_OUTPUT_ON_FAILURE ${EXT_BUILD_QUIET}
    STEP_TARGETS install)
endif()

TargetInstallDeps(PYTHON PYTHON_DEPENDS)

if(TARGET PATCH_BLD-install)
  ExternalProject_Add_StepDependencies(PYTHON_BLD patch PATCH_BLD-install)
endif()
