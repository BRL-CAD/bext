# Stock Metriko lacks the BRL-CAD chart fitter. Always use the patched
# headers for this component, even when system packages are preferred.
cad_enable(METRIKO "libged")
option(ENABLE_METRIKO "Build Metriko with BRL-CAD NURBS support" ON)

if (ENABLE_METRIKO)
  set(METRIKO_PATCH_FILES
    eigen-only.patch layout.patch nurbs.patch install.patch cxx17.patch
    reassign.patch matching.patch regrowth.patch coherence.patch
    branches.patch balance.patch region-performance.patch
  )
  git_submodule_init(metriko CMakeLists.txt
    PATCH_FILES ${METRIKO_PATCH_FILES}
    PATCH_COMMAND_VAR METRIKO_PATCH_COMMAND)
  RegisterDeps(METRIKO)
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
  # Re-stage existing snapshot builds on adoption. Their download
  # stamps predate the submodule and patch tracking in this wrapper.
  ExternalProject_Add_StepDependencies(METRIKO_BLD download "${CMAKE_CURRENT_LIST_FILE}")
  if (TARGET PATCH_BLD-install)
    ExternalProject_Add_StepDependencies(METRIKO_BLD patch PATCH_BLD-install)
  endif ()
  TargetInstallDeps(METRIKO METRIKO_DEPENDS)

  bext_install_license("${CMAKE_CURRENT_SOURCE_DIR}/metriko/LICENSE"
    "${DOC_LICENSE_DIR}/metriko.txt" NAME "Metriko")
endif ()
