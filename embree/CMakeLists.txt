
bext_enable(EMBREE)

if (ENABLE_EMBREE)

  set(EMBREE_PATCH_FILES "${CMAKE_CURRENT_SOURCE_DIR}/embree.patch"
    "${CMAKE_CURRENT_SOURCE_DIR}/embree_ispc_dependency.patch")
  if (MINGW)
    list(APPEND EMBREE_PATCH_FILES
      "${CMAKE_CURRENT_SOURCE_DIR}/embree_mingw_linker.patch")
  elseif (MSVC AND CMAKE_CXX_COMPILER_ID STREQUAL "IntelLLVM")
    list(APPEND EMBREE_PATCH_FILES
      "${CMAKE_CURRENT_SOURCE_DIR}/embree_intelllvm_driver.patch")
  endif ()
  git_submodule_init(embree CMakeLists.txt
    PATCH_FILES ${EMBREE_PATCH_FILES}
    PATCH_COMMAND_VAR EMBREE_PATCH_COMMAND)

  RegisterDeps(EMBREE)
  bext_tbb_find_args(TBB_FIND_ARGS)
  if (MSVC)
    # Embree deliberately installs the redistributable MSVC runtime.  Other
    # projects may record the same files in their native install manifests;
    # keep one stable owner for the shared copies.
    bext_component_ownership(embree
      "^bin/(msvcp140|vcruntime140(_1)?)[.]dll$")
  endif (MSVC)
  if (TARGET ZLIB_BLD)
    set(Z_PREFIX_STR "brl_")
  endif (TARGET ZLIB_BLD)

  ExternalProject_Add(EMBREE_BLD
    URL "${CMAKE_CURRENT_SOURCE_DIR}/embree"
    BUILD_ALWAYS ${EXT_BUILD_ALWAYS} ${LOG_OPTS}
    PATCH_COMMAND ${EMBREE_PATCH_COMMAND}
    CMAKE_ARGS
    -DCMAKE_FIND_PACKAGE_PREFER_CONFIG=ON
    ${BUILD_TYPE_SPECIFIER}
    $<$<BOOL:${ZLIB_TARGET}>:-DZ_PREFIX=ON>
    $<$<BOOL:${ZLIB_TARGET}>:-DZ_PREFIX_STR=${Z_PREFIX_STR}>
    ${TBB_FIND_ARGS}
    $<$<AND:$<BOOL:${USE_OSPRAY}>,$<BOOL:${ISPC_TARGET}>>:-DEMBREE_ISPC_EXECUTABLE=${CMAKE_BUNDLE_INSTALL_PREFIX}/${BIN_DIR}/ispc${CMAKE_EXECUTABLE_SUFFIX}>
    -DZLIB_ROOT=$<$<BOOL:${ZLIB_TARGET}>:${CMAKE_BUNDLE_INSTALL_PREFIX}>
    -DEMBREE_TUTORIALS=OFF
    $<$<BOOL:${USE_OSPRAY}>:-DEMBREE_ISPC_SUPPORT=ON>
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

  TargetInstallDeps(EMBREE EMBREE_DEPENDS)
  # ISPC use is conditional so it's not (currently) part of the deps file
  if (USE_OSPRAY AND TARGET ISPC_BLD)
    ExternalProject_Add_stepdependencies(EMBREE_BLD configure ISPC_BLD-install)
  endif (USE_OSPRAY AND TARGET ISPC_BLD)

  # Copy the license into position in CMAKE_BUNDLE_INSTALL_PREFIX
  bext_install_license(
    "${CMAKE_CURRENT_SOURCE_DIR}/embree/LICENSE.txt"
    "${DOC_LICENSE_DIR}/embree.txt"
    NAME "Embree")

endif (ENABLE_EMBREE)

# Local Variables:
# tab-width: 8
# mode: cmake
# indent-tabs-mode: t
# End:
# ex: shiftwidth=2 tabstop=8
