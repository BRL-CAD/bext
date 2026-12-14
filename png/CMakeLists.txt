# Decide if we're using png
cad_enable(PNG "libicv;libdm;libged;libgcv")

if (NOT ENABLE_PNG AND NOT DISABLE_PNG)

  # We generally don't want the Mac framework libpng...
  set(CMAKE_FIND_FRAMEWORK LAST)

  find_package(PNG)

  if (NOT PNG_FOUND AND NOT DEFINED ENABLE_PNG)
    set(ENABLE_PNG "ON" CACHE BOOL "Enable png build")
  endif (NOT PNG_FOUND AND NOT DEFINED ENABLE_PNG)

endif (NOT ENABLE_PNG AND NOT DISABLE_PNG)

set(ENABLE_PNG "${ENABLE_PNG}" CACHE BOOL "Enable png build")

# Decision made

if (ENABLE_PNG)

  # Current libpng honors SKIP_INSTALL_EXECUTABLES, but keep stale outputs
  # from older build trees out of downstream packages as well.
  bext_package_group(
    NAME png_cli
    CATEGORY AUXILIARY_TOOL
    PATTERNS "(^|/)(bin|libexec)/(pngfix|png-fix-itxt)([.]exe)?$")

  set(PNG_PATCH_FILES "${CMAKE_CURRENT_SOURCE_DIR}/png.patch")
  git_submodule_init(libpng CMakeLists.txt
    PATCH_FILES ${PNG_PATCH_FILES}
    PATCH_COMMAND_VAR PNG_PATCH_COMMAND)

  RegisterDeps(PNG)
  if (TARGET ZLIB_BLD)
    set(Z_PREFIX_STR "brl_")
  endif (TARGET ZLIB_BLD)
  set(PNG_AWK_ARGS "")
  if (APPLE AND EXISTS "/usr/bin/awk")
    set(PNG_AWK_ARGS "-DAWK:FILEPATH=/usr/bin/awk")
  endif ()
  ExternalProject_Add(PNG_BLD
    URL "${CMAKE_CURRENT_SOURCE_DIR}/libpng"
    BUILD_ALWAYS ${EXT_BUILD_ALWAYS} ${LOG_OPTS}
    PATCH_COMMAND ${PNG_PATCH_COMMAND}
    COMMAND ${CMAKE_COMMAND};-E;copy;${PROJECT_SOURCE_DIR}/CMake/FindZLIB.cmake;<SOURCE_DIR>/CMake/FindZLIB.cmake
    CMAKE_ARGS
    ${PNG_AWK_ARGS}
    ${BUILD_TYPE_SPECIFIER}
    $<$<BOOL:${ZLIB_TARGET}>:-DZ_PREFIX=ON>
    $<$<BOOL:${ZLIB_TARGET}>:-DZ_PREFIX_STR=${Z_PREFIX_STR}>
    -DZLIB_ROOT=$<$<BOOL:${ZLIB_TARGET}>:${CMAKE_BUNDLE_INSTALL_PREFIX}>
    $<$<BOOL:${ZLIB_TARGET}>:-DPNG_BUILD_ZLIB=OFF>
    -DPNG_LIB_NAME=${PNG_LIB_NAME}
    -DPNG_FRAMEWORK=OFF
    -DPNG_NO_DEBUG_POSTFIX=ON
    -DPNG_PREFIX=brl_
    -DPNG_STATIC=${BUILD_STATIC_LIBS}
    -DPNG_TESTS=OFF
    -DPNG_TOOLS=OFF
    -DSKIP_INSTALL_EXECUTABLES=ON -DSKIP_INSTALL_FILES=ON
    -DSKIP_INSTALL_EXPORT=ON
    -Dld-version-script=OFF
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

  TargetInstallDeps(PNG PNG_DEPENDS)

  # Copy the license into position in CMAKE_BUNDLE_INSTALL_PREFIX
  bext_install_license(
    "${CMAKE_CURRENT_SOURCE_DIR}/libpng/LICENSE"
    "${DOC_LICENSE_DIR}/png.txt"
    NAME "libpng")

endif (ENABLE_PNG)

# Local Variables:
# tab-width: 8
# mode: cmake
# indent-tabs-mode: t
# End:
# ex: shiftwidth=2 tabstop=8
