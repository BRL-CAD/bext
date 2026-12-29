# Togl - OpenGL widget for Tk, from the Tcl3D 1.0.2 source distribution
# (tcl3dOgl/Togl).  Tcl3D ships archives rather than Git tags, so the
# revision is the archive's SHA-256.  The bext patches are listed in
# togl/togl/README.brlcad once applied; each covers one topic.
cad_enable(TOGL "libtclcad")
bext_local_source(TOGL togl https://www.tcl3d.org/download/distributions/tcl3d-1.0.2.7z 64a64e0f1847863ae399db71d05a603d7ca9a25338061e2298c9fc873f38a4e5 CHECK_FILE togl.c)

if (ENABLE_TOGL)
  RegisterDeps(TOGL)

  # Applied in order.  The C API is platform neutral and the Cocoa backend
  # builds on it.
  bext_patch_command(TOGL_PATCH_COMMAND
    togl_no_glew.patch
    togl_no_build_info.patch
    togl_tk_private.patch
    togl_warnings.patch
    togl_names.patch
    togl_export.patch
    togl_c_api.patch
    togl_cocoa.patch
    togl_cmake.patch
    togl_share.patch
    togl_failed_create.patch
    togl_resize.patch
    togl_host.patch
  )

  if (TARGET TK_BLD)
    set(togl_tcl_root "${CMAKE_BUNDLE_INSTALL_PREFIX}")
    set(togl_tk_root "${CMAKE_BUNDLE_INSTALL_PREFIX}")
  else ()
    get_filename_component(togl_tcl_root "${TCL_INCLUDE_PATH}" DIRECTORY)
    get_filename_component(togl_tk_root "${TK_INCLUDE_PATH}" DIRECTORY)
  endif ()

  set(togl_platform_args)
  if (APPLE)
    list(APPEND togl_platform_args -DCMAKE_INSTALL_NAME_DIR=@rpath)
  endif ()

  ExternalProject_Add(TOGL_BLD
    URL "${CMAKE_CURRENT_SOURCE_DIR}/togl"
    BUILD_ALWAYS ${EXT_BUILD_ALWAYS} ${LOG_OPTS}
    PATCH_COMMAND ${TOGL_PATCH_COMMAND}
    CMAKE_ARGS
    ${BUILD_TYPE_SPECIFIER}
    ${togl_platform_args}
    -DCMAKE_C_COMPILER=${CMAKE_C_COMPILER}
    -DCMAKE_INSTALL_PREFIX=${CMAKE_BUNDLE_INSTALL_PREFIX}
    -DCMAKE_INSTALL_INCLUDEDIR:PATH=${INCLUDE_DIR}
    -DCMAKE_INSTALL_LIBDIR:PATH=${LIB_DIR}
    -DCMAKE_INSTALL_BINDIR:PATH=${BIN_DIR}
    -DCMAKE_INSTALL_RPATH=${CMAKE_BUNDLE_INSTALL_PREFIX}/${LIB_DIR}
    -DTCL_ROOT=${togl_tcl_root}
    -DTK_ROOT=${togl_tk_root}
    LOG_CONFIGURE ${EXT_BUILD_QUIET}
    LOG_BUILD ${EXT_BUILD_QUIET}
    LOG_INSTALL ${EXT_BUILD_QUIET}
    LOG_OUTPUT_ON_FAILURE ${EXT_BUILD_QUIET}
    STEP_TARGETS install
  )
  TargetInstallDeps(TOGL TOGL_DEPENDS)
  if (TARGET PATCH_BLD-install)
    ExternalProject_Add_StepDependencies(TOGL_BLD patch PATCH_BLD-install)
  endif ()

  bext_install_license(
    "${CMAKE_CURRENT_SOURCE_DIR}/licenses/togl.txt"
    "${DOC_LICENSE_DIR}/togl.txt"
    NAME "Togl")
  bext_install_license(
    "${CMAKE_CURRENT_SOURCE_DIR}/licenses/tcl3d.txt"
    "${DOC_LICENSE_DIR}/tcl3d.txt"
    NAME "Tcl3D")
endif ()

# Local Variables:
# tab-width: 8
# mode: cmake
# indent-tabs-mode: t
# End:
# ex: shiftwidth=2 tabstop=8
