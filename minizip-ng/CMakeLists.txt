
bext_enable(MINIZIP_NG)

if (ENABLE_MINIZIP_NG)

  git_submodule_init(minizip-ng CMakeLists.txt
    PATCH_FILES "${CMAKE_CURRENT_SOURCE_DIR}/minizip_dependency_targets.patch"
    PATCH_COMMAND_VAR MINIZIP_NG_PATCH_COMMAND)

  RegisterDeps(MINIZIP_NG)
  if (TARGET ZLIB_BLD)
    set(Z_PREFIX_STR "brl_")
  endif (TARGET ZLIB_BLD)

  ExternalProject_Add(MINIZIP_NG_BLD
    URL "${CMAKE_CURRENT_SOURCE_DIR}/minizip-ng"
    BUILD_ALWAYS ${EXT_BUILD_ALWAYS} ${LOG_OPTS}
    PATCH_COMMAND ${MINIZIP_NG_PATCH_COMMAND}
    COMMAND ${CMAKE_COMMAND} -E copy ${PROJECT_SOURCE_DIR}/CMake/FindZLIB.cmake <SOURCE_DIR>/cmake/FindZLIB.cmake
    CMAKE_ARGS
    ${BUILD_TYPE_SPECIFIER}
    $<$<BOOL:${ZLIB_TARGET}>:-DZ_PREFIX=ON>
    $<$<BOOL:${ZLIB_TARGET}>:-DZ_PREFIX_STR=${Z_PREFIX_STR}>
    # minizip prefers zlib-ng when both are installed. Use the bundle's
    # zlib when we build it so consumers can resolve the same dependency.
    $<$<BOOL:${ZLIB_TARGET}>:-DCMAKE_DISABLE_FIND_PACKAGE_ZLIBNG=ON>
    -DZLIB_ROOT=$<$<BOOL:${ZLIB_TARGET}>:${CMAKE_BUNDLE_INSTALL_PREFIX}>
    -Dzstd_ROOT=$<$<BOOL:${ZSTD_TARGET}>:${CMAKE_BUNDLE_INSTALL_PREFIX}>
    -DMZ_LIB_SUFFIX=-ng
    # FreeCAD uses the unzip compatibility API.
    -DMZ_COMPAT=ON
    -DMZ_FETCH_LIBS=OFF
    -DMZ_BZIP2=OFF
    -DMZ_ICONV=OFF
    -DMZ_LIBBSD=OFF
    -DMZ_LIBCOMP=OFF
    -DMZ_LZMA=OFF
    -DMZ_OPENSSL=OFF
    -DBIN_DIR=${BIN_DIR}
    -DLIB_DIR=${LIB_DIR}
    -DBUILD_STATIC_LIBS=${BUILD_STATIC_LIBS}
    -DCMAKE_POSITION_INDEPENDENT_CODE=ON
    -DCMAKE_CXX_COMPILER=${CMAKE_CXX_COMPILER}
    -DCMAKE_C_COMPILER=${CMAKE_C_COMPILER}
    -DCMAKE_INSTALL_PREFIX=${CMAKE_BUNDLE_INSTALL_PREFIX}
    -DCMAKE_INSTALL_LIBDIR:PATH=${LIB_DIR}
    -DCMAKE_INSTALL_RPATH=${CMAKE_BUNDLE_INSTALL_PREFIX}/${LIB_DIR}
    LOG_CONFIGURE ${EXT_BUILD_QUIET}
    LOG_BUILD ${EXT_BUILD_QUIET}
    LOG_INSTALL ${EXT_BUILD_QUIET}
    LOG_OUTPUT_ON_FAILURE ${EXT_BUILD_QUIET}
    STEP_TARGETS install
    )

  TargetInstallDeps(MINIZIP_NG MINIZIP_NG_DEPENDS)

  # Copy the license into position in CMAKE_BUNDLE_INSTALL_PREFIX
  bext_install_license(
    "${CMAKE_CURRENT_SOURCE_DIR}/minizip-ng/LICENSE"
    "${DOC_LICENSE_DIR}/minizip-ng.txt"
    NAME "minizip-ng")

endif (ENABLE_MINIZIP_NG)

# Local Variables:
# tab-width: 8
# mode: cmake
# indent-tabs-mode: t
# End:
# ex: shiftwidth=2 tabstop=8

