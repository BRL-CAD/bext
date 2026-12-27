if(NOT ENABLE_NINJA)
  return()
endif()

git_submodule_init(ninja configure.py)
RegisterDeps(NINJA)

get_filename_component(NINJA_INSTALL_DIR "${NINJA_EXECUTABLE}" DIRECTORY)

set(ninja_platform)
if(MINGW)
  # Native Windows Python reports win32 even when the compiler is MinGW.
  set(ninja_platform --platform=mingw)
endif()

ExternalProject_Add(NINJA_BLD
  URL "${CMAKE_CURRENT_SOURCE_DIR}/ninja"
  BUILD_IN_SOURCE ON
  BUILD_ALWAYS ${EXT_BUILD_ALWAYS} ${LOG_OPTS}
  CONFIGURE_COMMAND ""
  BUILD_COMMAND "${Python3_EXECUTABLE}" <SOURCE_DIR>/configure.py
    --bootstrap ${ninja_platform} --with-python=${Python3_EXECUTABLE}
  INSTALL_COMMAND "${CMAKE_COMMAND}" -E make_directory
    "${NINJA_INSTALL_DIR}"
  COMMAND "${CMAKE_COMMAND}" -E copy_if_different
    <SOURCE_DIR>/ninja${CMAKE_EXECUTABLE_SUFFIX} "${NINJA_EXECUTABLE}"
  LOG_BUILD ${EXT_BUILD_QUIET}
  LOG_INSTALL ${EXT_BUILD_QUIET}
  LOG_OUTPUT_ON_FAILURE ${EXT_BUILD_QUIET}
  STEP_TARGETS install)

TargetInstallDeps(NINJA NINJA_DEPENDS)
