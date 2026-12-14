
bext_enable(LLVM)

if (ENABLE_LLVM)

  set(LLVM_PATCH_FILES)
  if (TARGET ZLIB_BLD)
    list(APPEND LLVM_PATCH_FILES
      "${CMAKE_CURRENT_SOURCE_DIR}/llvm_zlib_brl.patch")
  endif ()
  if (MSVC AND CMAKE_CXX_COMPILER_ID STREQUAL "IntelLLVM")
    list(APPEND LLVM_PATCH_FILES
      "${CMAKE_CURRENT_SOURCE_DIR}/llvm_icx_repl.patch")
  endif ()
  set(LLVM_INPUT_FILES
    "${CMAKE_CURRENT_SOURCE_DIR}/llvm_distribution.cmake"
    "${CMAKE_CURRENT_SOURCE_DIR}/llvm_targets.cmake"
  )
  if (LLVM_PATCH_FILES)
    git_submodule_init(llvm-project llvm/CMakeLists.txt
      PATCH_FILES ${LLVM_PATCH_FILES}
      INPUT_FILES ${LLVM_INPUT_FILES}
      PATCH_COMMAND_VAR LLVM_PATCH_COMMAND)
  else ()
    git_submodule_init(llvm-project llvm/CMakeLists.txt
      INPUT_FILES ${LLVM_INPUT_FILES})
  endif ()

  RegisterDeps(LLVM)
  # LLVM installs its own Ninja pools, including memory-heavy TableGen jobs.
  set(LLVM_BUILD_LIMITS
    -DLLVM_PARALLEL_COMPILE_JOBS=${BEXT_BUILD_JOBS}
    -DLLVM_PARALLEL_LINK_JOBS=${BEXT_LINK_JOBS}
    -DLLVM_PARALLEL_TABLEGEN_JOBS=${BEXT_BUILD_JOBS}
  )
  set(LLVM_GENERATOR_ARGS)
  set(LLVM_GENERATOR_CMAKE_ARGS)
  get_property(LLVM_PARENT_MULTI_CONFIG GLOBAL PROPERTY GENERATOR_IS_MULTI_CONFIG)
  if (LLVM_PARENT_MULTI_CONFIG)
    if(NOT NINJA_EXECUTABLE)
      find_program(NINJA_EXECUTABLE NAMES ninja ninja-build REQUIRED)
    endif()
    list(APPEND LLVM_GENERATOR_ARGS CMAKE_GENERATOR Ninja)
    list(APPEND LLVM_GENERATOR_CMAKE_ARGS
      -DCMAKE_MAKE_PROGRAM=${NINJA_EXECUTABLE})
  endif ()
  set(LLVM_DISTRIBUTION_COMMANDS
    BUILD_COMMAND ${CMAKE_COMMAND} --build <BINARY_DIR>
      --target distribution
    INSTALL_COMMAND ${CMAKE_COMMAND} --build <BINARY_DIR>
      --target install-distribution
  )
  set(llvm_tool_pattern
    "^bin/(amdgpu-arch|clang[^/]*|llvm-[^/]*|nvptx-arch)([.]exe)?$")
  bext_component_ownership(llvm "${llvm_tool_pattern}")
  bext_package_group(
    NAME llvm_tools
    CATEGORY BUILD_TOOL
    PATTERNS "${llvm_tool_pattern}")

  if (TARGET ZLIB_BLD)
    set(Z_PREFIX_STR "brl_")
  endif (TARGET ZLIB_BLD)

  if (WIN32)
    # MSBuild can also parallelize compilation within each project.
    list(APPEND LLVM_BUILD_LIMITS -DLLVM_COMPILER_JOBS=${BEXT_BUILD_JOBS})

    # LLVM doesn't accept an empty CMAKE_BUILD_TYPE
    get_property(isMultiConfig GLOBAL PROPERTY GENERATOR_IS_MULTI_CONFIG)
    set(BUILD_TYPE_SPECIFIER)
    if (isMultiConfig)
      set(BUILD_TYPE_SPECIFIER "-DCMAKE_BUILD_TYPE=$<CONFIG>")
    else ()
      if (NOT CMAKE_BUILD_TYPE)
	set(BUILD_TYPE_SPECIFIER "-DCMAKE_BUILD_TYPE=Release")
      else (NOT CMAKE_BUILD_TYPE)
	set(BUILD_TYPE_SPECIFIER "-DCMAKE_BUILD_TYPE=${CMAKE_BUILD_TYPE}")
      endif (NOT CMAKE_BUILD_TYPE)
    endif ()

    ExternalProject_Add(LLVM_BLD
      URL "${CMAKE_CURRENT_SOURCE_DIR}/llvm-project"
      SOURCE_SUBDIR llvm
      ${LLVM_GENERATOR_ARGS}
      BUILD_ALWAYS ${EXT_BUILD_ALWAYS} ${LOG_OPTS}
      PATCH_COMMAND ${LLVM_PATCH_COMMAND}
      COMMAND ${CMAKE_COMMAND};-E;copy;${PROJECT_SOURCE_DIR}/CMake/FindZLIB.cmake;<SOURCE_DIR>/cmake/Modules/FindZLIB.cmake
      CMAKE_ARGS
      -C ${CMAKE_CURRENT_SOURCE_DIR}/llvm_targets.cmake
      -C ${CMAKE_CURRENT_SOURCE_DIR}/llvm_distribution.cmake
      ${LLVM_GENERATOR_CMAKE_ARGS}
      ${BUILD_TYPE_SPECIFIER}
      $<$<BOOL:${ZLIB_TARGET}>:-DZ_PREFIX=ON>
      $<$<BOOL:${ZLIB_TARGET}>:-DZ_PREFIX_STR=${Z_PREFIX_STR}>
      -DZLIB_ROOT=$<$<BOOL:${ZLIB_TARGET}>:${CMAKE_BUNDLE_INSTALL_PREFIX}>
      -DLLVM_BUILD_DOCS=OFF
      -DLLVM_BUILD_EXAMPLES=OFF
      -DCLANG_ENABLE_LIBXML2=OFF
      -DLLVM_ENABLE_LIBEDIT=OFF
      -DLLVM_ENABLE_LIBXML2=OFF
      -DLLVM_ENABLE_LIBPFM=OFF
      -DLLVM_ENABLE_PROJECTS=clang
      -DLLVM_ENABLE_RUNTIMES=
      -DLLVM_ENABLE_ZSTD=OFF
      -DLLVM_ENABLE_ASSERTIONS=OFF
      ${LLVM_BUILD_LIMITS}
      -DLLVM_OPTIMIZED_TABLEGEN=ON
      -DLLVM_BUILD_LLVM_DYLIB=OFF
      -DLLVM_BUILD_LLVM_C_DYLIB=OFF
      -DLLVM_INCLUDE_TESTS=OFF
      -DLLVM_INCLUDE_EXAMPLES=OFF
      -DLLVM_INCLUDE_BENCHMARKS=OFF
      -DLLVM_INCLUDE_DOCS=OFF
      -DBIN_DIR=${BIN_DIR}
      -DLIB_DIR=${LIB_DIR}
      -DCMAKE_CXX_COMPILER=${CMAKE_CXX_COMPILER}
      -DCMAKE_C_COMPILER=${CMAKE_C_COMPILER}
      -DPython3_EXECUTABLE:FILEPATH=${Python3_EXECUTABLE}
      -DCMAKE_INSTALL_PREFIX=${CMAKE_BUNDLE_INSTALL_PREFIX}
      -DCMAKE_INSTALL_LIBDIR:PATH=${LIB_DIR}
      -DCMAKE_INSTALL_RPATH=${CMAKE_BUNDLE_INSTALL_PREFIX}/${LIB_DIR}
      # we don't need LLVM itself to be debuggable.  Prevents .pdb and .ilk bloat.
      # NOTE: the quotes must wrap the entire -D argument, not just the value.
      # Writing -DVAR="..." leaves the double-quotes as literal characters in the
      # generated configure command; on Windows Debug builds those literal quotes
      # (plus the embedded space in the linker flags) corrupt child-process argv
      # parsing and bleed a stray quote onto the following -B path.  Wrapping the
      # whole argument lets CMake consume the quotes as delimiters.
      "-DCMAKE_CXX_FLAGS_DEBUG=$<$<CONFIG:Debug>:/DEBUG:NONE>"
      "-DCMAKE_EXE_LINKER_FLAGS_DEBUG=$<$<CONFIG:Debug>:/DEBUG:NONE /INCREMENTAL:NO>"
      ${LLVM_DISTRIBUTION_COMMANDS}
      LOG_CONFIGURE ${EXT_BUILD_QUIET}
      LOG_BUILD ${EXT_BUILD_QUIET}
      LOG_INSTALL ${EXT_BUILD_QUIET}
      LOG_OUTPUT_ON_FAILURE ${EXT_BUILD_QUIET}
      STEP_TARGETS install
      )
  else (WIN32)

    if (NOT "${CMAKE_BUILD_TYPE}" STREQUAL "Release")
      message("NOTE:  Forcing CMAKE_BUILD_TYPE to Release for LLVM compile.  The Debug build configurations of LLVM are EXTREMELY space intensive (to the tune of 50+ gigabytes) and there aren't many scenarios in BRL-CAD usage where we would need to debug into LLVM itself.  If things are that dire the setting in bext/llvm/CMakeLists.txt can be manually edited, but be aware you will need a a few hundred gigabytes of free disk space to handle both the LLVM build/install itself and the copies the BRL-CAD build will make.")
    endif (NOT "${CMAKE_BUILD_TYPE}" STREQUAL "Release")

    ExternalProject_Add(LLVM_BLD
      URL "${CMAKE_CURRENT_SOURCE_DIR}/llvm-project"
      SOURCE_SUBDIR llvm
      ${LLVM_GENERATOR_ARGS}
      BUILD_ALWAYS ${EXT_BUILD_ALWAYS} ${LOG_OPTS}
      PATCH_COMMAND ${LLVM_PATCH_COMMAND}
      COMMAND ${CMAKE_COMMAND};-E;copy;${PROJECT_SOURCE_DIR}/CMake/FindZLIB.cmake;<SOURCE_DIR>/cmake/Modules/FindZLIB.cmake
      CMAKE_ARGS
      -C ${CMAKE_CURRENT_SOURCE_DIR}/llvm_targets.cmake
      -C ${CMAKE_CURRENT_SOURCE_DIR}/llvm_distribution.cmake
      ${LLVM_GENERATOR_CMAKE_ARGS}
      -DCMAKE_BUILD_TYPE=Release
      $<$<BOOL:${ZLIB_TARGET}>:-DZ_PREFIX=ON>
      $<$<BOOL:${ZLIB_TARGET}>:-DZ_PREFIX_STR=${Z_PREFIX_STR}>
      -DZLIB_ROOT=$<$<BOOL:${ZLIB_TARGET}>:${CMAKE_BUNDLE_INSTALL_PREFIX}>
      -DLLVM_BUILD_DOCS=OFF
      -DLLVM_BUILD_EXAMPLES=OFF
      -DCLANG_ENABLE_LIBXML2=OFF
      -DLLVM_ENABLE_LIBEDIT=OFF
      -DLLVM_ENABLE_LIBXML2=OFF
      -DLLVM_ENABLE_LIBPFM=OFF
      -DLLVM_ENABLE_PROJECTS=clang
      -DLLVM_ENABLE_RUNTIMES=
      -DLLVM_ENABLE_ZSTD=OFF
      -DLLVM_ENABLE_ASSERTIONS=OFF
      ${LLVM_BUILD_LIMITS}
      -DLLVM_OPTIMIZED_TABLEGEN=ON
      -DLLVM_BUILD_LLVM_DYLIB=OFF
      -DLLVM_BUILD_LLVM_C_DYLIB=OFF
      -DLLVM_INCLUDE_TESTS=OFF
      -DLLVM_INCLUDE_EXAMPLES=OFF
      -DLLVM_INCLUDE_BENCHMARKS=OFF
      -DLLVM_INCLUDE_DOCS=OFF
      -DBIN_DIR=${BIN_DIR}
      -DLIB_DIR=${LIB_DIR}
      -DCMAKE_CXX_COMPILER=${CMAKE_CXX_COMPILER}
      -DCMAKE_C_COMPILER=${CMAKE_C_COMPILER}
      -DPython3_EXECUTABLE:FILEPATH=${Python3_EXECUTABLE}
      -DCMAKE_INSTALL_PREFIX=${CMAKE_BUNDLE_INSTALL_PREFIX}
      -DCMAKE_INSTALL_LIBDIR:PATH=${LIB_DIR}
      -DCMAKE_INSTALL_RPATH=${CMAKE_BUNDLE_INSTALL_PREFIX}/${LIB_DIR}
      ${LLVM_DISTRIBUTION_COMMANDS}
      LOG_CONFIGURE ${EXT_BUILD_QUIET}
      LOG_BUILD ${EXT_BUILD_QUIET}
      LOG_INSTALL ${EXT_BUILD_QUIET}
      LOG_OUTPUT_ON_FAILURE ${EXT_BUILD_QUIET}
      STEP_TARGETS install
      )
  endif (WIN32)

  TargetInstallDeps(LLVM LLVM_DEPENDS)

  # Copy the license into position in CMAKE_BUNDLE_INSTALL_PREFIX
  bext_install_license(
    "${CMAKE_CURRENT_SOURCE_DIR}/llvm-project/llvm/LICENSE.TXT"
    "${DOC_LICENSE_DIR}/LLVM.txt"
    NAME "LLVM")

endif (ENABLE_LLVM)

# Local Variables:
# tab-width: 8
# mode: cmake
# indent-tabs-mode: t
# End:
# ex: shiftwidth=2 tabstop=8
