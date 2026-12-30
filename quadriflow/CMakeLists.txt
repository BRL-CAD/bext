cad_enable(QUADRIFLOW "libbrep;librt")
bext_local_source(QUADRIFLOW QuadriFlow https://github.com/BRL-CAD/QuadriFlow.git 393f8da239659ebc326de1085ead44ca98292a15)

if (ENABLE_QUADRIFLOW)
  if (NOT EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/QuadriFlow/src/layout.cpp")
    message(FATAL_ERROR "Use the brlcad branch of BRL-CAD/QuadriFlow in quadriflow/QuadriFlow")
  endif ()
  RegisterDeps(QUADRIFLOW)

  # ExternalProject has its own cache. Use the same Eigen selected by bext.
  bext_eigen_config_dir(Eigen3_DIR)

  ExternalProject_Add(QUADRIFLOW_BLD
    URL "${CMAKE_CURRENT_SOURCE_DIR}/QuadriFlow"
    BUILD_ALWAYS ${EXT_BUILD_ALWAYS} ${LOG_OPTS}
    CMAKE_ARGS
    ${BUILD_TYPE_SPECIFIER}
    -DBUILD_SHARED_LIBS=ON
    -DBUILD_STATIC_LIBS=${BUILD_STATIC_LIBS}
    -DQUADRIFLOW_BUILD_TESTS=OFF
    -DEigen3_DIR:PATH=${Eigen3_DIR}
    -DCMAKE_CXX_COMPILER=${CMAKE_CXX_COMPILER}
    -DCMAKE_INSTALL_PREFIX=${CMAKE_BUNDLE_INSTALL_PREFIX}
    -DCMAKE_INSTALL_BINDIR:PATH=${BIN_DIR}
    -DCMAKE_INSTALL_LIBDIR:PATH=${LIB_DIR}
    -DCMAKE_INSTALL_INCLUDEDIR:PATH=${INCLUDE_DIR}
    -DCMAKE_INSTALL_RPATH=${CMAKE_BUNDLE_INSTALL_PREFIX}/${LIB_DIR}
    LOG_CONFIGURE ${EXT_BUILD_QUIET}
    LOG_BUILD ${EXT_BUILD_QUIET}
    LOG_INSTALL ${EXT_BUILD_QUIET}
    LOG_OUTPUT_ON_FAILURE ${EXT_BUILD_QUIET}
    STEP_TARGETS install
  )
  TargetInstallDeps(QUADRIFLOW QUADRIFLOW_DEPENDS)

  bext_install_license(
    "${CMAKE_CURRENT_SOURCE_DIR}/QuadriFlow/LICENSE.txt"
    "${DOC_LICENSE_DIR}/quadriflow.txt"
    NAME "QuadriFlow")
  bext_install_license(
    "${CMAKE_CURRENT_SOURCE_DIR}/QuadriFlow/licenses/MaxFlow.txt"
    "${DOC_LICENSE_DIR}/quadriflow-maxflow.txt"
    NAME "QuadriFlow maximum flow")
endif ()

# Local Variables:
# tab-width: 8
# mode: cmake
# indent-tabs-mode: t
# End:
# ex: shiftwidth=2 tabstop=8
