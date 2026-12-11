if(NOT ENABLE_NINJA)
  return()
endif()

git_submodule_init(ninja CMakeLists.txt)
RegisterDeps(NINJA)

get_filename_component(NINJA_INSTALL_DIR "${NINJA_EXECUTABLE}" DIRECTORY)

set(ninja_runtime_install)
if(MSVC AND CMAKE_CXX_COMPILER_ID STREQUAL "IntelLLVM")
  get_filename_component(ninja_compiler_directory "${CMAKE_CXX_COMPILER}" DIRECTORY)
  find_file(ninja_math_runtime NAMES libmmd.dll
    HINTS "${ninja_compiler_directory}" NO_CACHE REQUIRED)
  list(APPEND ninja_runtime_install COMMAND "${CMAKE_COMMAND}" -E copy_if_different
    "${ninja_math_runtime}" "${NINJA_INSTALL_DIR}")
endif()

ExternalProject_Add(NINJA_BLD
  URL "${CMAKE_CURRENT_SOURCE_DIR}/ninja"
  BUILD_ALWAYS ${EXT_BUILD_ALWAYS} ${LOG_OPTS}
  CMAKE_ARGS
    -DCMAKE_CXX_COMPILER:FILEPATH=${CMAKE_CXX_COMPILER}
    -DCMAKE_MAKE_PROGRAM:FILEPATH=${CMAKE_MAKE_PROGRAM}
    -DCMAKE_BUILD_TYPE=Release
    -DBUILD_TESTING=OFF
    -DCMAKE_INSTALL_PREFIX:PATH=${CMAKE_NOBUNDLE_INSTALL_PREFIX}
    -DCMAKE_INSTALL_BINDIR:PATH=${BIN_DIR}
  BUILD_COMMAND "${CMAKE_COMMAND}" --build <BINARY_DIR>
    --config Release --parallel ${BEXT_BUILD_JOBS}
  INSTALL_COMMAND "${CMAKE_COMMAND}" --install <BINARY_DIR> --config Release
    ${ninja_runtime_install}
  LOG_CONFIGURE ${EXT_BUILD_QUIET}
  LOG_BUILD ${EXT_BUILD_QUIET}
  LOG_INSTALL ${EXT_BUILD_QUIET}
  LOG_OUTPUT_ON_FAILURE ${EXT_BUILD_QUIET}
  STEP_TARGETS install)

TargetInstallDeps(NINJA NINJA_DEPENDS)
