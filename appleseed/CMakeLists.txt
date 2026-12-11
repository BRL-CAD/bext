
bext_enable(APPLESEED)

if (ENABLE_APPLESEED)

  bext_sbom_selector(appleseed
    TARGET APPLESEED_BLD
    SCRIPT "${CMAKE_CURRENT_SOURCE_DIR}/SbomSelection.cmake"
    FUNCTION bext_appleseed_selected_packages
    CACHE "${CMAKE_CURRENT_BINARY_DIR}/APPLESEED_BLD-prefix/src/APPLESEED_BLD-build/CMakeCache.txt")

  include("${CMAKE_CURRENT_SOURCE_DIR}/Series.cmake")
  if (MINGW)
    list(APPEND APPLESEED_PATCH_FILES "${CMAKE_CURRENT_SOURCE_DIR}/appleseed_mingw_platform.patch")
  endif ()
  git_submodule_init(appleseed CMakeLists.txt
    PATCH_FILES ${APPLESEED_PATCH_FILES}
    INPUT_FILES "${CMAKE_CURRENT_SOURCE_DIR}/Series.cmake"
    PATCH_COMMAND_VAR APPLESEED_PATCH_COMMAND)

  RegisterDeps(APPLESEED)
  bext_tbb_find_args(TBB_FIND_ARGS)
  if (TARGET ZLIB_BLD)
    set(Z_PREFIX_STR "brl_")
  endif (TARGET ZLIB_BLD)
  set(APPLESEED_SIMD_ARGS)
  if (APPLE AND CMAKE_SYSTEM_PROCESSOR MATCHES "^(arm64|aarch64)")
    list(APPEND APPLESEED_SIMD_ARGS
      -DUSE_SSE=OFF
      -DUSE_SSE42=OFF
      -DUSE_AVX=OFF
      -DUSE_AVX2=OFF
      -DUSE_F16C=OFF
      )
  endif ()
  set(APPLESEED_CXX_FLAGS_ARGS)
  if (CMAKE_CXX_COMPILER_ID STREQUAL "IntelLLVM")
    # Vector headers index adjacent struct members as arrays, requiring
    # relaxed alias analysis when built with IntelLLVM. Keep the compiler's
    # default flags, including Windows C++ exception handling.
    list(APPEND APPLESEED_CXX_FLAGS_ARGS
      -DCMAKE_CXX_FLAGS_INIT:STRING=-fno-strict-aliasing)
  elseif (CMAKE_CXX_COMPILER_ID STREQUAL "MSVC")
    list(APPEND APPLESEED_CXX_FLAGS_ARGS
      -DCMAKE_CXX_FLAGS_INIT:STRING=/utf-8)
  endif ()

  ExternalProject_Add(APPLESEED_BLD
    URL "${CMAKE_CURRENT_SOURCE_DIR}/appleseed"
    BUILD_ALWAYS ${EXT_BUILD_ALWAYS} ${LOG_OPTS}
    PATCH_COMMAND ${APPLESEED_PATCH_COMMAND}
    CMAKE_ARGS
    -DCMAKE_FIND_PACKAGE_PREFER_CONFIG=ON
    ${BUILD_TYPE_SPECIFIER}
    ${APPLESEED_SIMD_ARGS}
    ${APPLESEED_CXX_FLAGS_ARGS}
    $<$<BOOL:${ZLIB_TARGET}>:-DZ_PREFIX=ON>
    $<$<BOOL:${ZLIB_TARGET}>:-DZ_PREFIX_STR=${Z_PREFIX_STR}>
    -DPCRE2_ROOT=$<$<BOOL:${PCRE2_TARGET}>:${CMAKE_BUNDLE_INSTALL_PREFIX}>
    -DSTRUETYPE_ROOT=${CMAKE_BUNDLE_INSTALL_PREFIX}
    -Dhapply_ROOT=${CMAKE_BUNDLE_INSTALL_PREFIX}
    -DEigen3_ROOT=$<$<BOOL:${EIGEN_BUNDLED}>:${CMAKE_NOBUNDLE_INSTALL_PREFIX}>
    -DEMBREE_ROOT=$<$<BOOL:${EMBREE_TARGET}>:${CMAKE_BUNDLE_INSTALL_PREFIX}>
    -DISPC_ROOT=$<$<BOOL:${ISPC_TARGET}>:${CMAKE_BUNDLE_INSTALL_PREFIX}>
    ${TBB_FIND_ARGS}
    -DJPEG_ROOT=$<$<BOOL:${JPEG_TARGET}>:${CMAKE_BUNDLE_INSTALL_PREFIX}>
    -DPNG_ROOT=$<$<BOOL:${PNG_TARGET}>:${CMAKE_BUNDLE_INSTALL_PREFIX}>
    -DTIFF_ROOT=$<$<BOOL:${TIFF_TARGET}>:${CMAKE_BUNDLE_INSTALL_PREFIX}>
    -DLLVM_ROOT=$<$<BOOL:${LLVM_TARGET}>:${CMAKE_BUNDLE_INSTALL_PREFIX}>
    -DLZ4_ROOT=$<$<BOOL:${LZ4_TARGET}>:${CMAKE_BUNDLE_INSTALL_PREFIX}>
    -DOPENCOLORIO_ROOT=$<$<BOOL:${OPENCOLORIO_TARGET}>:${CMAKE_BUNDLE_INSTALL_PREFIX}>
    -DOPENEXR_ROOT=$<$<BOOL:${OPENEXR_TARGET}>:${CMAKE_BUNDLE_INSTALL_PREFIX}>
    -DOPENIMAGEIO_ROOT=$<$<BOOL:${OPENIMAGEIO_TARGET}>:${CMAKE_BUNDLE_INSTALL_PREFIX}>
    -DOSL_ROOT=$<$<BOOL:${OSL_TARGET}>:${CMAKE_BUNDLE_INSTALL_PREFIX}>
    # appleseed locates the OSL tools (oslc shader compiler, oslinfo query tool)
    # via find_program() calls in its FindOSL.cmake that are malformed -- the
    # path hint is parsed as an additional program name -- so the tools are only
    # found if they happen to be on PATH, otherwise OSL_COMPILER / OSL_QUERY_INFO
    # end up empty.  That breaks the .osl->.oso build (command degrades to just
    # its flags, "'-O2' is not recognized") and the post-build copy of oslinfo
    # into the sandbox (cmake -E copy with an empty source).  Pass both tools
    # explicitly, as appleseed's own CI does; find_program() honors a pre-set var.
    -DOSL_COMPILER=$<$<BOOL:${OSL_TARGET}>:${CMAKE_BUNDLE_INSTALL_PREFIX}/${BIN_DIR}/oslc${CMAKE_EXECUTABLE_SUFFIX}>
    -DOSL_QUERY_INFO=$<$<BOOL:${OSL_TARGET}>:${CMAKE_BUNDLE_INSTALL_PREFIX}/${BIN_DIR}/oslinfo${CMAKE_EXECUTABLE_SUFFIX}>
    -DXERCES_C_ROOT=$<$<BOOL:${XERCES_C_TARGET}>:${CMAKE_BUNDLE_INSTALL_PREFIX}>
    -DZLIB_C_ROOT=$<$<BOOL:${ZLIB_TARGET}>:${CMAKE_BUNDLE_INSTALL_PREFIX}>
    -DWITH_STUDIO=OFF
    -DWITH_BENCH=OFF
    -DWITH_TOOLS=OFF
    -DWITH_PYTHON2_BINDINGS=OFF
    -DWITH_PYTHON3_BINDINGS=OFF
    -DINSTALL_TESTS=OFF
    -DINSTALL_API_EXAMPLES=OFF
    -DWARNINGS_AS_ERRORS=OFF
    -DUSE_FIND_PACKAGE_FOR_EMBREE=ON
    -DUSE_FIND_PACKAGE_FOR_EXR=ON
    -DUSE_FIND_PACKAGE_FOR_LZ4=ON
    -DUSE_FIND_PACKAGE_FOR_OCIO=ON
    -DUSE_FIND_PACKAGE_FOR_OIIO=ON
    -DUSE_FIND_PACKAGE_FOR_OSL=ON
    -DUSE_FIND_PACKAGE_FOR_XERCES=ON
    -DUSE_FIND_PACKAGE_FOR_ZLIB=ON
    -DBIN_DIR=${BIN_DIR}
    -DLIB_DIR=${LIB_DIR}
    -DBUILD_STATIC_LIBS=${BUILD_STATIC_LIBS}
    -DCMAKE_PREFIX_PATH=${CMAKE_BUNDLE_INSTALL_PREFIX}
    -DCMAKE_CXX_COMPILER=${CMAKE_CXX_COMPILER}
    -DCMAKE_C_COMPILER=${CMAKE_C_COMPILER}
    -DCMAKE_INSTALL_PREFIX=${CMAKE_BUNDLE_INSTALL_PREFIX}
    -DCMAKE_INSTALL_LIBDIR:PATH=${LIB_DIR}
    -DCMAKE_INSTALL_RPATH=${CMAKE_BUNDLE_INSTALL_PREFIX}/${LIB_DIR}
    -DOpenEXR_DIR=${CMAKE_BUNDLE_INSTALL_PREFIX}/${LIB_DIR}/cmake/OpenEXR
    LOG_CONFIGURE ${EXT_BUILD_QUIET}
    LOG_BUILD ${EXT_BUILD_QUIET}
    LOG_INSTALL ${EXT_BUILD_QUIET}
    LOG_OUTPUT_ON_FAILURE ${EXT_BUILD_QUIET}
    STEP_TARGETS install
    )

  TargetInstallDeps(APPLESEED APPLESEED_DEPENDS)

  # Copy the license into position in CMAKE_BUNDLE_INSTALL_PREFIX
  configure_file(
    ${CMAKE_CURRENT_SOURCE_DIR}/appleseed/LICENSE.txt
    ${DOC_LICENSE_DIR}/appleseed.txt
    COPYONLY
    )

endif (ENABLE_APPLESEED)

# Local Variables:
# tab-width: 8
# mode: cmake
# indent-tabs-mode: t
# End:
# ex: shiftwidth=2 tabstop=8
