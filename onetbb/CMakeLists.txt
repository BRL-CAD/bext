# Unless we have ENABLE_ALL set, based the building of oneTBB on
# the system detection results
bext_enable_all_default(ONETBB onetbb)

if (NOT ENABLE_ONETBB)

  # Optional probe: a missing TBB just turns on the local build below, so pass
  # QUIET to avoid CMake's verbose "could not find TBB config file" warning.
  find_package(TBB QUIET)

  if (NOT TBB_FOUND AND NOT DEFINED ENABLE_ONETBB)
    set(ENABLE_ONETBB "ON" CACHE BOOL "Enable oneTBB build")
  endif (NOT TBB_FOUND AND NOT DEFINED ENABLE_ONETBB)

endif (NOT ENABLE_ONETBB)
set(ENABLE_ONETBB "${ENABLE_ONETBB}" CACHE BOOL "Enable oneTBB build")

if (ENABLE_ONETBB)

  set(ONETBB_PATCH_FILES
    "${CMAKE_CURRENT_SOURCE_DIR}/onetbb_windows_loader.patch"
    "${CMAKE_CURRENT_SOURCE_DIR}/onetbb_optional_tcm.patch"
    "${CMAKE_CURRENT_SOURCE_DIR}/onetbb.patch")
  if (MINGW)
    list(APPEND ONETBB_PATCH_FILES
      "${CMAKE_CURRENT_SOURCE_DIR}/onetbb_mingw_tcm.patch")
  endif ()
  git_submodule_init(oneTBB CMakeLists.txt
    PATCH_FILES ${ONETBB_PATCH_FILES}
    PATCH_COMMAND_VAR ONETBB_PATCH_COMMAND)

  RegisterDeps(ONETBB)

  # lld treats undefined symbols named by a version script as an error.  The
  # oneTBB scripts include optional Intel runtime symbols that are not emitted
  # by Clang builds, so retain the scripts while allowing those entries to be
  # absent.
  set(ONETBB_LINKER_ARGS)
  if (NOT WIN32 AND NOT APPLE AND
      (CMAKE_CXX_COMPILER_LINKER_ID STREQUAL "LLD" OR
       CMAKE_LINKER MATCHES "(^|/)ld\\.lld$"))
    list(APPEND ONETBB_LINKER_ARGS
      -DCMAKE_SHARED_LINKER_FLAGS:STRING=-Wl,--undefined-version)
  endif ()

  ExternalProject_Add(ONETBB_BLD
    URL "${CMAKE_CURRENT_SOURCE_DIR}/oneTBB"
    BUILD_ALWAYS ${EXT_BUILD_ALWAYS} ${LOG_OPTS}
    PATCH_COMMAND ${ONETBB_PATCH_COMMAND}
    CMAKE_ARGS
    ${BUILD_TYPE_SPECIFIER}
    -DTBB_TEST=OFF
    -DBIN_DIR=${BIN_DIR}
    -DLIB_DIR=${LIB_DIR}
    -DBUILD_STATIC_LIBS=${BUILD_STATIC_LIBS}
    ${ONETBB_LINKER_ARGS}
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

  TargetInstallDeps(ONETBB ONETBB_DEPENDS)

  # Copy the license into position in CMAKE_BUNDLE_INSTALL_PREFIX
  bext_install_license(
    "${CMAKE_CURRENT_SOURCE_DIR}/oneTBB/LICENSE.txt"
    "${DOC_LICENSE_DIR}/oneTBB.txt"
    NAME "oneTBB")

endif (ENABLE_ONETBB)

# Local Variables:
# tab-width: 8
# mode: cmake
# indent-tabs-mode: t
# End:
# ex: shiftwidth=2 tabstop=8
