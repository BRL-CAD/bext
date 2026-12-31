cad_enable(METRIKO "libged")
bext_local_source(METRIKO metriko https://github.com/BRL-CAD/metriko.git 7932da98f2850924540bbac6fbb6bce736ebb23a)

if (ENABLE_METRIKO)
  RegisterDeps(METRIKO)

  # Keep the pinned checkout pristine. The NURBS tools and their tests
  # remain optional, so installing the headers needs only Eigen.
  set(METRIKO_PATCH_FILES
    eigen-only.patch layout.patch nurbs.patch install.patch cxx17.patch
    reassign.patch matching.patch regrowth.patch coherence.patch
    branches.patch balance.patch region-performance.patch
  )
  list(TRANSFORM METRIKO_PATCH_FILES PREPEND "${CMAKE_CURRENT_SOURCE_DIR}/")
  bext_patch_command(METRIKO_PATCH_COMMAND ${METRIKO_PATCH_FILES})
  set_property(DIRECTORY APPEND PROPERTY BEXT_REGISTERED_PATCH_FILES ${METRIKO_PATCH_FILES})
  bext_eigen_config_dir(Eigen3_DIR)

  ExternalProject_Add(METRIKO_BLD
    URL "${CMAKE_CURRENT_SOURCE_DIR}/metriko"
    BUILD_ALWAYS ${EXT_BUILD_ALWAYS} ${LOG_OPTS}
    PATCH_COMMAND ${METRIKO_PATCH_COMMAND}
    CMAKE_ARGS
    ${BUILD_TYPE_SPECIFIER}
    -DBUILD_TESTING=OFF
    -DSUITESPARSE=OFF
    -DENABLE_OPENMP=OFF
    -DEigen3_DIR:PATH=${Eigen3_DIR}
    -DCMAKE_CXX_COMPILER=${CMAKE_CXX_COMPILER}
    -DCMAKE_INSTALL_PREFIX=${CMAKE_NOBUNDLE_INSTALL_PREFIX}
    -DCMAKE_INSTALL_LIBDIR:PATH=${LIB_DIR}
    -DCMAKE_INSTALL_INCLUDEDIR:PATH=${INCLUDE_DIR}
    LOG_CONFIGURE ${EXT_BUILD_QUIET}
    LOG_BUILD ${EXT_BUILD_QUIET}
    LOG_INSTALL ${EXT_BUILD_QUIET}
    LOG_OUTPUT_ON_FAILURE ${EXT_BUILD_QUIET}
    STEP_TARGETS install
  )
  # Refresh the local source copy before replaying a changed patch series.
  # Later patches may have changed the context of earlier ones.
  ExternalProject_Add_StepDependencies(METRIKO_BLD download
    "${CMAKE_CURRENT_LIST_FILE}" ${METRIKO_PATCH_FILES})
  if (TARGET PATCH_BLD-install)
    ExternalProject_Add_StepDependencies(METRIKO_BLD patch PATCH_BLD-install)
  endif ()
  TargetInstallDeps(METRIKO METRIKO_DEPENDS)

  bext_install_license("${CMAKE_CURRENT_SOURCE_DIR}/metriko/LICENSE"
    "${DOC_LICENSE_DIR}/metriko.txt" NAME "Metriko")
endif ()
