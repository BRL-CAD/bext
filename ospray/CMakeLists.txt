
bext_enable(OSPRAY)

if (ENABLE_OSPRAY)

  set(OSPRAY_PATCH_FILES "${CMAKE_CURRENT_SOURCE_DIR}/ospray.patch"
    "${CMAKE_CURRENT_SOURCE_DIR}/ospray_ispc_dependency.patch")
  if (MINGW)
    list(APPEND OSPRAY_PATCH_FILES
      "${CMAKE_CURRENT_SOURCE_DIR}/ospray_mingw_resource.patch"
      "${CMAKE_CURRENT_SOURCE_DIR}/ospray_mingw_link.patch")
  elseif (MSVC AND CMAKE_CXX_COMPILER_ID STREQUAL "IntelLLVM")
    list(APPEND OSPRAY_PATCH_FILES
      "${CMAKE_CURRENT_SOURCE_DIR}/ospray_intelllvm_driver.patch")
  endif ()
  git_submodule_init(ospray CMakeLists.txt
    PATCH_FILES ${OSPRAY_PATCH_FILES}
    PATCH_COMMAND_VAR OSPRAY_PATCH_COMMAND)

  RegisterDeps(OSPRAY)
  bext_tbb_find_args(TBB_FIND_ARGS)

  set(OSPRAY_ISA_ARGS)
  if (APPLE AND CMAKE_SYSTEM_PROCESSOR MATCHES "^(arm64|aarch64)")
    list(APPEND OSPRAY_ISA_ARGS
      -DOSPRAY_BUILD_ISA=NEON2X
      )
  endif ()

  ExternalProject_Add(OSPRAY_BLD
    URL "${CMAKE_CURRENT_SOURCE_DIR}/ospray"
    BUILD_ALWAYS ${EXT_BUILD_ALWAYS} ${LOG_OPTS}
    # rkcommon is bundled at 1.15.4 but ospray pins rkcommon EXACT to
    # RKCOMMON_VERSION_REQUIRED (1.14.0).  rkcommon's config uses SameMajorVersion
    # compatibility, so a non-EXACT find accepts 1.15.4 for a 1.14.0 request (and
    # ospray's own installed config already uses find_dependency without EXACT).
    # The patch drops the EXACT keyword from the build-time find_package.
    PATCH_COMMAND ${OSPRAY_PATCH_COMMAND}
    CMAKE_ARGS
    -DCMAKE_FIND_PACKAGE_PREFER_CONFIG=ON
    -DCMAKE_POLICY_DEFAULT_CMP0074=NEW
    ${BUILD_TYPE_SPECIFIER}
    $<$<BOOL:${EMBREE_TARGET}>:-Uembree_DIR>
    $<$<BOOL:${EMBREE_TARGET}>:-Dembree_ROOT=${CMAKE_BUNDLE_INSTALL_PREFIX}>
    $<$<BOOL:${RKCOMMON_TARGET}>:-Urkcommon_DIR>
    $<$<BOOL:${RKCOMMON_TARGET}>:-Drkcommon_ROOT=${CMAKE_BUNDLE_INSTALL_PREFIX}>
    $<$<BOOL:${ISPC_TARGET}>:-DISPC_EXECUTABLE=${CMAKE_BUNDLE_INSTALL_PREFIX}/${BIN_DIR}/ispc${CMAKE_EXECUTABLE_SUFFIX}>
    ${TBB_FIND_ARGS}
    # Build the OIDN-backed denoiser FrameOp module.  OpenImageDenoise_ROOT
    # points find_package at the OIDN we built into the bundle prefix.
    -DOSPRAY_MODULE_DENOISER=ON
    # Cached package directories take precedence over OpenImageDenoise_ROOT.
    $<$<BOOL:${OIDN_TARGET}>:-UOpenImageDenoise_DIR>
    $<$<BOOL:${OIDN_TARGET}>:-DOpenImageDenoise_ROOT=${CMAKE_BUNDLE_INSTALL_PREFIX}>
    -DOSPRAY_ENABLE_VOLUMES=OFF
    -DOSPRAY_ENABLE_APPS=OFF
    ${OSPRAY_ISA_ARGS}
    -DBIN_DIR=${BIN_DIR}
    -DLIB_DIR=${LIB_DIR}
    -DBUILD_STATIC_LIBS=${BUILD_STATIC_LIBS}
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

  TargetInstallDeps(OSPRAY OSPRAY_DEPENDS)

  # Copy the license into position in CMAKE_BUNDLE_INSTALL_PREFIX
  bext_install_license(
    "${CMAKE_CURRENT_SOURCE_DIR}/ospray/LICENSE.txt"
    "${DOC_LICENSE_DIR}/ospray.txt"
    NAME "OSPRay")

endif (ENABLE_OSPRAY)

# Local Variables:
# tab-width: 8
# mode: cmake
# indent-tabs-mode: t
# End:
# ex: shiftwidth=2 tabstop=8
