# Decide if we're using Eigen
cad_enable(EIGEN "libbg;libbn;librt")

unset(EIGEN_BUNDLED CACHE)

if (NOT ENABLE_EIGEN AND NOT DISABLE_EIGEN)

  # https://eigen.tuxfamily.org/dox/TopicCMakeGuide.html
  find_package(Eigen3 NO_MODULE)

  if (NOT TARGET Eigen3::Eigen)
    set(ENABLE_EIGEN "ON" CACHE BOOL "Enable Eigen build")
  endif (NOT TARGET Eigen3::Eigen)

endif (NOT ENABLE_EIGEN AND NOT DISABLE_EIGEN)

set(ENABLE_EIGEN "${ENABLE_EIGEN}" CACHE BOOL "Enable Eigen build")

# Decision made

if (ENABLE_EIGEN)

  set(EIGEN_PATCH_FILES "${CMAKE_CURRENT_SOURCE_DIR}/eigen_common.patch")
  if (APPLE)
    list(APPEND EIGEN_PATCH_FILES
      "${CMAKE_CURRENT_SOURCE_DIR}/eigen_macos.patch")
  endif (APPLE)
  if (MSVC)
    list(APPEND EIGEN_PATCH_FILES
      "${CMAKE_CURRENT_SOURCE_DIR}/eigen_msvc.patch")
  endif (MSVC)
  if (MINGW)
    list(APPEND EIGEN_PATCH_FILES
      "${CMAKE_CURRENT_SOURCE_DIR}/eigen_mingw_exports.patch")
  endif ()

  git_submodule_init(eigen CMakeLists.txt
    PATCH_FILES ${EIGEN_PATCH_FILES}
    PATCH_COMMAND_VAR EIGEN_PATCH_COMMAND)

  RegisterDeps(EIGEN)

  ExternalProject_Add(EIGEN_BLD
    URL "${CMAKE_CURRENT_SOURCE_DIR}/eigen"
    BUILD_ALWAYS ${EXT_BUILD_ALWAYS} ${LOG_OPTS}
    PATCH_COMMAND ${EIGEN_PATCH_COMMAND}
    CMAKE_ARGS
    -DBUILD_TESTING=OFF
    -DEIGEN_BUILD_DOC=OFF
    -DEIGEN_BUILD_PKGCONFIG=OFF
    ${BUILD_TYPE_SPECIFIER}
    -DBIN_DIR=${BIN_DIR}
    -DLIB_DIR=${LIB_DIR}
    -DBUILD_STATIC_LIBS=${BUILD_STATIC_LIBS}
    -DCMAKE_CXX_COMPILER=${CMAKE_CXX_COMPILER}
    -DCMAKE_C_COMPILER=${CMAKE_C_COMPILER}
    -DCMAKE_Fortran_COMPILER=OFF
    -DCMAKE_INSTALL_PREFIX=${CMAKE_NOBUNDLE_INSTALL_PREFIX}
    -DCMAKE_INSTALL_LIBDIR:PATH=${LIB_DIR}
    -DCMAKE_INSTALL_RPATH=${CMAKE_BUNDLE_INSTALL_PREFIX}/${LIB_DIR}
    LOG_CONFIGURE ${EXT_BUILD_QUIET}
    LOG_BUILD ${EXT_BUILD_QUIET}
    LOG_INSTALL ${EXT_BUILD_QUIET}
    LOG_OUTPUT_ON_FAILURE ${EXT_BUILD_QUIET}
    STEP_TARGETS install
    )

  TargetInstallDeps(EIGEN EIGEN_DEPENDS)

  set(EIGEN_BUNDLED TRUE CACHE BOOL "Eigen bundle flag")

endif (ENABLE_EIGEN)

# Local Variables:
# tab-width: 8
# mode: cmake
# indent-tabs-mode: t
# End:
# ex: shiftwidth=2 tabstop=8
