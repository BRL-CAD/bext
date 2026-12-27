# Decide if we're using zlib - it's used by almost everything,
# so if lower level libs than these add it as a dependency
# this list should be updated
cad_enable(ZLIB "libbrep;libicv;libgcv")

bext_enable(ZLIB)

# Decision made

if (ENABLE_ZLIB)

  set(ZLIB_PATCH_FILES "${CMAKE_CURRENT_SOURCE_DIR}/zlib_ng_output_names.patch")
  git_submodule_init(zlib-ng zlib-ng.h.in
    PATCH_FILES ${ZLIB_PATCH_FILES}
    PATCH_COMMAND_VAR ZLIB_PATCH_COMMAND)

  RegisterDeps(ZLIB)

  set(Z_PREFIX_STR "brl_")
  mark_as_advanced(Z_PREFIX_STR)

  set(ZLIB_SHARED_OUTPUT_NAME zlib_brl)
  if(WIN32)
    set(ZLIB_STATIC_OUTPUT_NAME zlib_brl-static)
  else()
    set(ZLIB_STATIC_OUTPUT_NAME zlib_brl)
  endif()

  ExternalProject_Add(ZLIB_BLD
    URL "${CMAKE_CURRENT_SOURCE_DIR}/zlib-ng"
    BUILD_ALWAYS ${EXT_BUILD_ALWAYS} ${LOG_OPTS}
    PATCH_COMMAND ${ZLIB_PATCH_COMMAND}
    CMAKE_ARGS
    ${BUILD_TYPE_SPECIFIER}
    -DCMAKE_POSITION_INDEPENDENT_CODE=ON
    -DZLIB_COMPAT=ON
    -DZLIB_SYMBOL_PREFIX=${Z_PREFIX_STR}
    -DZLIB_SHARED_OUTPUT_NAME=${ZLIB_SHARED_OUTPUT_NAME}
    -DZLIB_STATIC_OUTPUT_NAME=${ZLIB_STATIC_OUTPUT_NAME}
    -DZLIB_ENABLE_TESTS=OFF
    -DZLIBNG_ENABLE_TESTS=OFF
    -DWITH_BENCHMARK_APPS=OFF
    -DCMAKE_C_COMPILER=${CMAKE_C_COMPILER}
    -DCMAKE_INSTALL_PREFIX=${CMAKE_BUNDLE_INSTALL_PREFIX}
    -DCMAKE_INSTALL_BINDIR:PATH=${BIN_DIR}
    -DCMAKE_INSTALL_INCLUDEDIR:PATH=${INCLUDE_DIR}
    -DCMAKE_INSTALL_LIBDIR:PATH=${LIB_DIR}
    -DCMAKE_INSTALL_RPATH=${CMAKE_BUNDLE_INSTALL_PREFIX}/${LIB_DIR}
    LOG_CONFIGURE ${EXT_BUILD_QUIET}
    LOG_BUILD ${EXT_BUILD_QUIET}
    LOG_INSTALL ${EXT_BUILD_QUIET}
    LOG_OUTPUT_ON_FAILURE ${EXT_BUILD_QUIET}
    STEP_TARGETS install
    )

  set_property(TARGET ZLIB_BLD PROPERTY BEXT_STATIC_LIBRARY
    "${CMAKE_BUNDLE_INSTALL_PREFIX}/${LIB_DIR}/${CMAKE_STATIC_LIBRARY_PREFIX}${ZLIB_STATIC_OUTPUT_NAME}${CMAKE_STATIC_LIBRARY_SUFFIX}")
  TargetInstallDeps(ZLIB ZLIB_DEPENDS)

  # Copy the license into position in CMAKE_BUNDLE_INSTALL_PREFIX
  bext_install_license(
    "${CMAKE_CURRENT_SOURCE_DIR}/zlib-ng/LICENSE.md"
    "${DOC_LICENSE_DIR}/zlib.txt"
    NAME "zlib-ng")

endif (ENABLE_ZLIB)

# Local Variables:
# tab-width: 8
# mode: cmake
# indent-tabs-mode: t
# End:
# ex: shiftwidth=2 tabstop=8
