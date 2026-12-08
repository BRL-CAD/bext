# Decide if we're using Adaptagrams
cad_enable(ADAPTAGRAMS libged)

bext_enable(Adaptagrams COMPONENTS avoid cola dialect topology)

# Decision made

if (ENABLE_ADAPTAGRAMS)

  set(ADAPTAGRAMS_PATCH_FILES
    ${CMAKE_CURRENT_SOURCE_DIR}/adaptagrams_cmake.patch
    ${CMAKE_CURRENT_SOURCE_DIR}/adaptagrams_portability.patch
    ${CMAKE_CURRENT_SOURCE_DIR}/adaptagrams_release_safety.patch
    ${CMAKE_CURRENT_SOURCE_DIR}/adaptagrams_wshadow_avoid_core.patch
    ${CMAKE_CURRENT_SOURCE_DIR}/adaptagrams_wshadow_avoid_routing.patch
    ${CMAKE_CURRENT_SOURCE_DIR}/adaptagrams_wshadow_cola_core.patch
    ${CMAKE_CURRENT_SOURCE_DIR}/adaptagrams_wshadow_cola_constraints.patch
    ${CMAKE_CURRENT_SOURCE_DIR}/adaptagrams_wshadow_cola_layout.patch
    ${CMAKE_CURRENT_SOURCE_DIR}/adaptagrams_wshadow_dialect.patch
    ${CMAKE_CURRENT_SOURCE_DIR}/adaptagrams_wshadow_topology.patch
    ${CMAKE_CURRENT_SOURCE_DIR}/adaptagrams_wshadow_vpsc.patch
    ${CMAKE_CURRENT_SOURCE_DIR}/adaptagrams_compiler.patch
    ${CMAKE_CURRENT_SOURCE_DIR}/adaptagrams_include_dirs.patch
    ${CMAKE_CURRENT_SOURCE_DIR}/adaptagrams_header_fileset.patch
    ${CMAKE_CURRENT_SOURCE_DIR}/adaptagrams_windows_dll.patch
  )
  git_submodule_init(adaptagrams cola/COPYING
    PATCH_FILES ${ADAPTAGRAMS_PATCH_FILES}
    PATCH_COMMAND_VAR ADAPTAGRAMS_PATCH_COMMAND)

  RegisterDeps(ADAPTAGRAMS)

  ExternalProject_Add(ADAPTAGRAMS_BLD
    URL ${CMAKE_CURRENT_SOURCE_DIR}/adaptagrams
    BUILD_ALWAYS ${EXT_BUILD_ALWAYS} ${LOG_OPTS}
    PATCH_COMMAND ${ADAPTAGRAMS_PATCH_COMMAND}
    CMAKE_ARGS
    ${BUILD_TYPE_SPECIFIER}
    -DBUILD_SHARED_LIBS=ON
    -DBUILD_STATIC_LIBS=${BUILD_STATIC_LIBS}
    -DBUILD_SWIG_PYTHON=OFF
    -DBUILD_TESTS=OFF
    -DENABLE_CCACHE=OFF
    -DLIB_DIR=${LIB_DIR}
    -DCMAKE_WINDOWS_EXPORT_ALL_SYMBOLS=ON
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

  TargetInstallDeps(ADAPTAGRAMS ADAPTAGRAMS_DEPENDS)

  bext_install_license(
    "${CMAKE_CURRENT_SOURCE_DIR}/adaptagrams/cola/LICENSE"
    "${DOC_LICENSE_DIR}/adaptagrams.txt"
    NAME "Adaptagrams")

endif (ENABLE_ADAPTAGRAMS)

# Local Variables:
# tab-width: 8
# mode: cmake
# indent-tabs-mode: t
# End:
# ex: shiftwidth=2 tabstop=8
