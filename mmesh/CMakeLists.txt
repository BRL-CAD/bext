# Decide if we're using mmesh
cad_enable(MMESH "libbg")

bext_enable(MMESH)

# Decision made

if (ENABLE_MMESH)

  set(MMESH_PATCH_FILES "${CMAKE_CURRENT_SOURCE_DIR}/mmesh_sse3_load.patch")
  if (MSVC)
    list(APPEND MMESH_PATCH_FILES
      "${CMAKE_CURRENT_SOURCE_DIR}/mmesh_windows_types.patch")
  endif ()
  git_submodule_init(mmesh CMakeLists.txt
    PATCH_FILES ${MMESH_PATCH_FILES}
    PATCH_COMMAND_VAR MMESH_PATCH_COMMAND)

  RegisterDeps(MMESH)

  ExternalProject_Add(MMESH_BLD
    URL "${CMAKE_CURRENT_SOURCE_DIR}/mmesh"
    BUILD_ALWAYS ${EXT_BUILD_ALWAYS} ${LOG_OPTS}
    PATCH_COMMAND ${MMESH_PATCH_COMMAND}
    CMAKE_ARGS
    -DMMESH_BUILD_EXAMPLES=OFF
    ${BUILD_TYPE_SPECIFIER}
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

  TargetInstallDeps(MMESH MMESH_DEPENDS)

  # Copy the license into position in CMAKE_BUNDLE_INSTALL_PREFIX
  bext_install_license(
    "${CMAKE_CURRENT_SOURCE_DIR}/mmesh/LICENSE"
    "${DOC_LICENSE_DIR}/mmesh.txt"
    NAME "MMesh")

endif (ENABLE_MMESH)

# Local Variables:
# tab-width: 8
# mode: cmake
# indent-tabs-mode: t
# End:
# ex: shiftwidth=2 tabstop=8

