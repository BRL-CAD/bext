set(ninja_preference_defined OFF)
if(DEFINED ENABLE_NINJA)
  set(ninja_preference_defined ON)
endif()

bext_enable_all_default(NINJA ninja)
if(NOT ENABLE_NINJA OR DISABLE_NINJA)
  find_program(NINJA_EXECUTABLE NAMES ninja ninja-build)
endif()

if(NINJA_EXECUTABLE AND (NOT ENABLE_NINJA OR DISABLE_NINJA))
  set(ENABLE_NINJA OFF CACHE BOOL "Build the private Ninja executable" FORCE)
elseif(DISABLE_NINJA OR (ninja_preference_defined AND NOT ENABLE_NINJA))
  message(FATAL_ERROR
    "Ninja is required when the private Ninja build is disabled")
else()
  set(ENABLE_NINJA ON CACHE BOOL "Build the private Ninja executable" FORCE)
endif()
unset(ninja_preference_defined)

if(NOT ENABLE_NINJA)
  return()
endif()

git_submodule_init(ninja configure.py)
RegisterDeps(NINJA)

set(NINJA_INSTALL_DIR "${CMAKE_NOBUNDLE_INSTALL_PREFIX}/${BIN_DIR}")
set(NINJA_EXECUTABLE
  "${NINJA_INSTALL_DIR}/ninja${CMAKE_EXECUTABLE_SUFFIX}"
  CACHE FILEPATH "Ninja build executable" FORCE)

ExternalProject_Add(NINJA_BLD
  URL "${CMAKE_CURRENT_SOURCE_DIR}/ninja"
  BUILD_IN_SOURCE ON
  BUILD_ALWAYS ${EXT_BUILD_ALWAYS} ${LOG_OPTS}
  CONFIGURE_COMMAND ""
  BUILD_COMMAND "${Python3_EXECUTABLE}" <SOURCE_DIR>/configure.py
    --bootstrap --with-python=${Python3_EXECUTABLE}
  INSTALL_COMMAND "${CMAKE_COMMAND}" -E make_directory
    "${NINJA_INSTALL_DIR}"
  COMMAND "${CMAKE_COMMAND}" -E copy_if_different
    <SOURCE_DIR>/ninja${CMAKE_EXECUTABLE_SUFFIX} "${NINJA_EXECUTABLE}"
  LOG_BUILD ${EXT_BUILD_QUIET}
  LOG_INSTALL ${EXT_BUILD_QUIET}
  LOG_OUTPUT_ON_FAILURE ${EXT_BUILD_QUIET}
  STEP_TARGETS install)

TargetInstallDeps(NINJA NINJA_DEPENDS)
