# Decide if we're using stepcode
cad_enable(STEPCODE "conv")

bext_enable(STEPCODE)

# Decision made

if (ENABLE_STEPCODE)

  # BRL-CAD uses these generators while compiling its STEP converters, but
  # they are not runtime components of the installed application.
  bext_package_group(
    NAME stepcode_generators
    CATEGORY BUILD_TOOL
    PATTERNS "(^|/)(bin|libexec)/(check-express|exp2cxx|exppp)([.]exe)?$")

  set(STEPCODE_PATCH_FILES
    "${CMAKE_CURRENT_SOURCE_DIR}/stepcode_complex_string_pool.patch"
    "${CMAKE_CURRENT_SOURCE_DIR}/stepcode_lemon.patch"
    "${CMAKE_CURRENT_SOURCE_DIR}/stepcode_lazy_index.patch"
    "${CMAKE_CURRENT_SOURCE_DIR}/stepcode_lazy_adjacency.patch"
    "${CMAKE_CURRENT_SOURCE_DIR}/stepcode_mingw_exports.patch"
    "${CMAKE_CURRENT_SOURCE_DIR}/stepcode_override.patch")
  git_submodule_init(stepcode CMakeLists.txt PATCH_FILES ${STEPCODE_PATCH_FILES})
  bext_patch_command(STEPCODE_PATCH_COMMAND ${STEPCODE_PATCH_FILES})

  RegisterDeps(STEPCODE)

  # For OSX, we need CMAKE_INSTALL_NAME_DIR
  set(CMAKE_INSTALL_NAME_DIR "@rpath")

  ExternalProject_Add(STEPCODE_BLD
    URL "${CMAKE_CURRENT_SOURCE_DIR}/stepcode"
    BUILD_ALWAYS ${EXT_BUILD_ALWAYS} ${LOG_OPTS}
    PATCH_COMMAND ${CMAKE_COMMAND};-DSOURCE_DIR=${CMAKE_CURRENT_SOURCE_DIR}/stepcode;-DDEST_DIR=<SOURCE_DIR>;-P;${CMAKE_CURRENT_SOURCE_DIR}/RefreshSource.cmake
    COMMAND ${STEPCODE_PATCH_COMMAND}
    CMAKE_ARGS
    ${BUILD_TYPE_SPECIFIER}
    -DBIN_DIR=${BIN_DIR}
    -DLIB_DIR=${LIB_DIR}
    -DBUILD_STATIC_LIBS=OFF
    -DCMAKE_CXX_COMPILER=${CMAKE_CXX_COMPILER}
    -DCMAKE_C_COMPILER=${CMAKE_C_COMPILER}
    -DCMAKE_INSTALL_PREFIX=${CMAKE_BUNDLE_INSTALL_PREFIX}
    -DCMAKE_INSTALL_LIBDIR:PATH=${LIB_DIR}
    -DCMAKE_INSTALL_RPATH=${CMAKE_BUNDLE_INSTALL_PREFIX}/${LIB_DIR}
    -DCMAKE_INSTALL_NAME_DIR=${CMAKE_INSTALL_NAME_DIR}
    $<$<BOOL:${PERPLEX_TARGET}>:-DLEMON_ROOT=${CMAKE_NOBUNDLE_INSTALL_PREFIX}>
    $<$<BOOL:${PERPLEX_TARGET}>:-DPERPLEX_ROOT=${CMAKE_NOBUNDLE_INSTALL_PREFIX}>
    $<$<BOOL:${PERPLEX_TARGET}>:-DPERPLEX_TEMPLATE=${CMAKE_NOBUNDLE_INSTALL_PREFIX}/${DATA_DIR}/perplex/perplex_template.c>
    $<$<BOOL:${PERPLEX_TARGET}>:-DRE2C_ROOT=${CMAKE_NOBUNDLE_INSTALL_PREFIX}>
    -DSC_BUILD_SCHEMAS=
    -DSC_EXP2CXX_CHUNK_SIZE=64:8
    -DSC_ENABLE_COVERAGE=OFF
    -DSC_ENABLE_TESTING=OFF
    -DSC_IS_SUBBUILD=ON
    -DSC_PYTHON_GENERATOR=OFF
    LOG_CONFIGURE ${EXT_BUILD_QUIET}
    LOG_BUILD ${EXT_BUILD_QUIET}
    LOG_INSTALL ${EXT_BUILD_QUIET}
    LOG_OUTPUT_ON_FAILURE ${EXT_BUILD_QUIET}
    STEP_TARGETS install
    )

  TargetInstallDeps(STEPCODE STEPCODE_DEPENDS)

  # Copy the license into position in CMAKE_BUNDLE_INSTALL_PREFIX
  configure_file(
    ${CMAKE_CURRENT_SOURCE_DIR}/stepcode/COPYING
    ${DOC_LICENSE_DIR}/stepcode.txt
    COPYONLY
    )

endif(ENABLE_STEPCODE)

# Local Variables:
# tab-width: 8
# mode: cmake
# indent-tabs-mode: t
# End:
# ex: shiftwidth=2 tabstop=8
