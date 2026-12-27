cad_enable(OBOL "libBObol;libdm")
bext_local_source(OBOL obol https://github.com/starseeker/obol 8bd92ccc79189e396d6e5f489e3b40124d674c20)

if (ENABLE_OBOL)
  RegisterDeps(OBOL)

  set(OBOL_PATCH_FILES)
  bext_patch_command(OBOL_PATCH_COMMAND ${OBOL_PATCH_FILES})

  # Use bext's name-mangled OSMesa to avoid symbol conflicts with system OpenGL.
  ExternalProject_Add(OBOL_BLD
    URL "${CMAKE_CURRENT_SOURCE_DIR}/obol"
    BUILD_ALWAYS ${EXT_BUILD_ALWAYS} ${LOG_OPTS}
    PATCH_COMMAND ${OBOL_PATCH_COMMAND}
    CMAKE_ARGS
    ${BUILD_TYPE_SPECIFIER}
    -DBUILD_SHARED_LIBS=ON
    -DOBOL_FETCH_SUBMODULES=OFF
    -DOBOL_BUILD_BUNDLED_OSMESA=OFF
    -DOBOL_USE_SWRAST=$<BOOL:${OSMESA_TARGET}>
    $<$<BOOL:${OSMESA_TARGET}>:-DOSMesa_ROOT=${CMAKE_BUNDLE_INSTALL_PREFIX}>
    -DCMAKE_CXX_COMPILER=${CMAKE_CXX_COMPILER}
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
  TargetInstallDeps(OBOL OBOL_DEPENDS)

  bext_install_license(
    "${CMAKE_CURRENT_SOURCE_DIR}/obol/COPYING"
    "${DOC_LICENSE_DIR}/obol.txt"
    NAME "Obol"
  )
endif ()

# Local Variables:
# tab-width: 8
# mode: cmake
# indent-tabs-mode: t
# End:
# ex: shiftwidth=2 tabstop=8
