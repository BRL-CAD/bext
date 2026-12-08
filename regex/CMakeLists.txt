# Decide if we're using regex
cad_enable(REGEX "librt")

bext_enable(REGEX)

# Decision made

if (ENABLE_REGEX)

  set(REGEX_PATCH_FILES "${CMAKE_CURRENT_SOURCE_DIR}/regex_windows_headers.patch")
  git_submodule_init(regex regex2.h
    PATCH_FILES ${REGEX_PATCH_FILES}
    PATCH_COMMAND_VAR REGEX_PATCH_COMMAND)

  RegisterDeps(REGEX)

  set(REGEX_PREFIX_STR "libregex_")

  # Platform differences in default linker behavior make it difficult to
  # guarantee that our libregex symbols will override libc. We'll avoid the
  # issue by renaming our libregex symbols to be incompatible with libc.
  ExternalProject_Add(REGEX_BLD
    URL "${CMAKE_CURRENT_SOURCE_DIR}/regex"
    BUILD_ALWAYS ${EXT_BUILD_ALWAYS} ${LOG_OPTS}
    PATCH_COMMAND ${REGEX_PATCH_COMMAND}
    CMAKE_ARGS
    ${BUILD_TYPE_SPECIFIER}
    -DBIN_DIR=${BIN_DIR}
    -DLIB_DIR=${LIB_DIR}
    -DBUILD_STATIC_LIBS=${BUILD_STATIC_LIBS}
    -DCMAKE_CXX_COMPILER=${CMAKE_CXX_COMPILER}
    -DCMAKE_C_COMPILER=${CMAKE_C_COMPILER}
    -DCMAKE_INSTALL_PREFIX=${CMAKE_BUNDLE_INSTALL_PREFIX}
    -DREGEX_PREFIX_STR=${REGEX_PREFIX_STR}
    -DCMAKE_INSTALL_LIBDIR:PATH=${LIB_DIR}
    -DCMAKE_INSTALL_RPATH=${CMAKE_BUNDLE_INSTALL_PREFIX}/${LIB_DIR}
    -DCMAKE_POSITION_INDEPENDENT_CODE=ON
    LOG_CONFIGURE ${EXT_BUILD_QUIET}
    LOG_BUILD ${EXT_BUILD_QUIET}
    LOG_INSTALL ${EXT_BUILD_QUIET}
    LOG_OUTPUT_ON_FAILURE ${EXT_BUILD_QUIET}
    STEP_TARGETS install
    )

  TargetInstallDeps(REGEX REGEX_DEPENDS)

  # Copy the license into position in CMAKE_BUNDLE_INSTALL_PREFIX
  bext_install_license(
    "${CMAKE_CURRENT_SOURCE_DIR}/regex/COPYRIGHT"
    "${DOC_LICENSE_DIR}/regex.txt"
    NAME "regex")

endif (ENABLE_REGEX)

# Local Variables:
# tab-width: 8
# mode: cmake
# indent-tabs-mode: t
# End:
# ex: shiftwidth=2 tabstop=8

