cad_enable(OPENQMC "librt")
bext_local_source(OPENQMC
  OpenQMC
  https://github.com/AcademySoftwareFoundation/openqmc
  72617f52751d53a4ca49f60fd0cb4f5946236f2f)

if (ENABLE_OPENQMC)
  RegisterDeps(OPENQMC)

  # Keep integration changes here rather than modifying the snapshot.
  set(OPENQMC_PATCH_FILES)
  bext_patch_command(OPENQMC_PATCH_COMMAND ${OPENQMC_PATCH_FILES})

  ExternalProject_Add(OPENQMC_BLD
    URL "${CMAKE_CURRENT_SOURCE_DIR}/OpenQMC"
    BUILD_ALWAYS ${EXT_BUILD_ALWAYS} ${LOG_OPTS}
    PATCH_COMMAND ${OPENQMC_PATCH_COMMAND}
    CMAKE_ARGS
    ${BUILD_TYPE_SPECIFIER}
    -DOPENQMC_ARCH_TYPE=Scalar
    -DOPENQMC_BUILD_CABI=OFF
    -DOPENQMC_BUILD_TESTING=OFF
    -DOPENQMC_BUILD_TOOLS=OFF
    -DCMAKE_CXX_COMPILER=${CMAKE_CXX_COMPILER}
    -DCMAKE_INSTALL_PREFIX=${CMAKE_BUNDLE_INSTALL_PREFIX}
    -DCMAKE_INSTALL_LIBDIR:PATH=${LIB_DIR}
    LOG_CONFIGURE ${EXT_BUILD_QUIET}
    LOG_BUILD ${EXT_BUILD_QUIET}
    LOG_INSTALL ${EXT_BUILD_QUIET}
    LOG_OUTPUT_ON_FAILURE ${EXT_BUILD_QUIET}
    STEP_TARGETS install
  )

  bext_install_license(
    "${CMAKE_CURRENT_SOURCE_DIR}/OpenQMC/LICENSE"
    "${DOC_LICENSE_DIR}/openqmc.txt"
    NAME "OpenQMC"
  )
endif ()

# Local Variables:
# tab-width: 8
# mode: cmake
# indent-tabs-mode: t
# End:
# ex: shiftwidth=2 tabstop=8
