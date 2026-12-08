# Decide if we're using zlib - it's used by almost everything,
# so if lower level libs than these add it as a dependency
# this list should be updated
cad_enable(ZLIB "libbrep;libicv;libgcv")

bext_enable(ZLIB)

# Decision made

if (ENABLE_ZLIB)

  set(ZLIB_PATCH_FILES
    "${CMAKE_CURRENT_SOURCE_DIR}/zlib_cmake.patch"
    "${CMAKE_CURRENT_SOURCE_DIR}/zlib_prefix.patch")
  git_submodule_init(zlib zlib.h PATCH_FILES ${ZLIB_PATCH_FILES})
  bext_patch_command(ZLIB_PATCH_COMMAND ${ZLIB_PATCH_FILES})

  RegisterDeps(ZLIB)

  set(Z_PREFIX_STR "brl_")
  mark_as_advanced(Z_PREFIX_STR)

  set(ZLIB_HEADER_SCRIPT
    ${CMAKE_CURRENT_SOURCE_DIR}/zlib_patch_header.cmake
    )
  set(ZLIB_HEADER_SOURCE_ARG "-DZLIB_SOURCE_DIR=<SOURCE_DIR>")

  ExternalProject_Add(ZLIB_BLD
    URL "${CMAKE_CURRENT_SOURCE_DIR}/zlib"
    BUILD_ALWAYS ${EXT_BUILD_ALWAYS} ${LOG_OPTS}
    PATCH_COMMAND ${CMAKE_COMMAND};${ZLIB_HEADER_SOURCE_ARG};-DZLIB_HEADER_ACTION=prepare;-P;${ZLIB_HEADER_SCRIPT}
    COMMAND ${ZLIB_PATCH_COMMAND}
    COMMAND ${CMAKE_COMMAND};${ZLIB_HEADER_SOURCE_ARG};-DZLIB_HEADER_ACTION=finalize;-P;${ZLIB_HEADER_SCRIPT}
    CMAKE_ARGS
    ${BUILD_TYPE_SPECIFIER}
    -DZLIB_PREFIX=${Z_PREFIX_STR}
    -DZLIB_BUILD_TESTING=OFF
    -DCMAKE_C_COMPILER=${CMAKE_C_COMPILER}
    -DCMAKE_INSTALL_PREFIX=${CMAKE_BUNDLE_INSTALL_PREFIX}
    -DCMAKE_INSTALL_BINDIR:PATH=${BIN_DIR}
    -DCMAKE_INSTALL_LIBDIR:PATH=${LIB_DIR}
    -DCMAKE_INSTALL_RPATH=${CMAKE_BUNDLE_INSTALL_PREFIX}/${LIB_DIR}
    LOG_CONFIGURE ${EXT_BUILD_QUIET}
    LOG_BUILD ${EXT_BUILD_QUIET}
    LOG_INSTALL ${EXT_BUILD_QUIET}
    LOG_OUTPUT_ON_FAILURE ${EXT_BUILD_QUIET}
    STEP_TARGETS install
    )

  TargetInstallDeps(ZLIB ZLIB_DEPENDS)

  # Copy the license into position in CMAKE_BUNDLE_INSTALL_PREFIX
  bext_install_license(
    "${CMAKE_CURRENT_SOURCE_DIR}/zlib/LICENSE"
    "${DOC_LICENSE_DIR}/zlib.txt"
    NAME "zlib")

endif (ENABLE_ZLIB)

# Local Variables:
# tab-width: 8
# mode: cmake
# indent-tabs-mode: t
# End:
# ex: shiftwidth=2 tabstop=8
