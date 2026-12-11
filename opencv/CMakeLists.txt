# Decide if we're using opencv
cad_enable(OPENCV "gtools")

bext_enable(OpenCV)

# Decision made

if (ENABLE_OPENCV)

  bext_sbom_selector(opencv
    TARGET OPENCV_BLD
    SCRIPT "${CMAKE_CURRENT_SOURCE_DIR}/SbomSelection.cmake"
    FUNCTION bext_opencv_selected_packages
    CACHE "${CMAKE_CURRENT_BINARY_DIR}/OPENCV_BLD-prefix/src/OPENCV_BLD-build/CMakeCache.txt")

  bext_package_group(
    NAME opencv_cli
    CATEGORY AUXILIARY_TOOL
    PATTERNS
    "(^|/)(bin|libexec)/opencv_version(_win32)?([.]exe)?$"
    "(^|/)(bin|libexec)/setup_vars_opencv[^/]*[.](cmd|sh)$"
  )

  # Classic Intel's flag conflict handling drops AVX2 when adding POPCNT.
  # IntelLLVM needs OpenCV's independent GCC/Clang ISA flags instead.
  set(OPENCV_PATCH_FILES
    "${CMAKE_CURRENT_SOURCE_DIR}/opencv.patch"
    "${CMAKE_CURRENT_SOURCE_DIR}/opencv_intelllvm.patch")
  set(OPENCV_CMAKE_MODULES
    "${PROJECT_SOURCE_DIR}/CMake/FindZLIB.cmake"
    "${PROJECT_SOURCE_DIR}/CMake/FindPNG.cmake"
    "${PROJECT_SOURCE_DIR}/CMake/CheckImageCodecs.cmake")
  git_submodule_init(opencv CMakeLists.txt
    PATCH_FILES ${OPENCV_PATCH_FILES}
    INPUT_FILES ${OPENCV_CMAKE_MODULES}
    PATCH_COMMAND_VAR OPENCV_PATCH_COMMAND)

  RegisterDeps(OPENCV)
  if (TARGET ZLIB_BLD)
    set(Z_PREFIX_STR "brl_")
  endif (TARGET ZLIB_BLD)

  ExternalProject_Add(OPENCV_BLD
    URL "${CMAKE_CURRENT_SOURCE_DIR}/opencv"
    BUILD_ALWAYS ${EXT_BUILD_ALWAYS} ${LOG_OPTS}
    PATCH_COMMAND ${OPENCV_PATCH_COMMAND}
    COMMAND ${CMAKE_COMMAND} -E copy ${OPENCV_CMAKE_MODULES} "<SOURCE_DIR>/cmake/"
    CMAKE_ARGS
    -DMIN_VER_CMAKE=3.19
    ${BUILD_TYPE_SPECIFIER}
    $<$<BOOL:${ZLIB_TARGET}>:-DZ_PREFIX=ON>
    $<$<BOOL:${ZLIB_TARGET}>:-DZ_PREFIX_STR=${Z_PREFIX_STR}>
    $<$<BOOL:${ZLIB_TARGET}>:-DZLIB_ROOT=${CMAKE_BUNDLE_INSTALL_PREFIX}>
    $<$<BOOL:${PNG_TARGET}>:-DPNG_ROOT=${CMAKE_BUNDLE_INSTALL_PREFIX}>
    $<$<BOOL:${TIFF_TARGET}>:-DTIFF_ROOT=${CMAKE_BUNDLE_INSTALL_PREFIX}>
    # FindTIFF's nested config search uses the mixed-case package name.
    # Clear an earlier system result so reconfiguration honors this prefix.
    $<$<BOOL:${TIFF_TARGET}>:-UTiff_DIR>
    $<$<BOOL:${TIFF_TARGET}>:-DTiff_ROOT=${CMAKE_BUNDLE_INSTALL_PREFIX}>
    -DBIN_DIR=${BIN_DIR}
    -DLIB_DIR=${LIB_DIR}
    -DCMAKE_INSTALL_LIBDIR:PATH=${LIB_DIR}
    -DOPENCV_CONFIG_INSTALL_PATH=${LIB_DIR}/cmake/opencv4
    -DOPENCV_SETUPVARS_INSTALL_PATH=${BIN_DIR}
    -DOPENCV_SKIP_CMAKE_ROOT_CONFIG=ON
    -DOPENCV_GENERATE_SETUPVARS=OFF
    -DBUILD_STATIC_LIBS=${BUILD_STATIC_LIBS}
    -DCMAKE_CXX_COMPILER=${CMAKE_CXX_COMPILER}
    -DCMAKE_C_COMPILER=${CMAKE_C_COMPILER}
    -DCMAKE_INSTALL_PREFIX=${CMAKE_BUNDLE_INSTALL_PREFIX}
    -DCMAKE_INSTALL_LIBDIR:PATH=${LIB_DIR}
    -DCMAKE_INSTALL_RPATH=${CMAKE_BUNDLE_INSTALL_PREFIX}/${LIB_DIR}
    -DBUILD_IPP_IW=OFF
    -DBUILD_ITT=OFF
    -DBUILD_JAVA=OFF
    -DBUILD_JPEG=OFF
    -DBUILD_PNG=OFF
    -DBUILD_PERF_TESTS=OFF
    -DBUILD_TIFF=OFF
    -DBUILD_ZLIB=OFF
    -DBUILD_TESTS=OFF
    -DBUILD_opencv_apps=OFF
    -DBUILD_opencv_calib3d=OFF
    -DBUILD_opencv_core=ON
    -DBUILD_opencv_dnn=OFF
    -DBUILD_opencv_features2d=ON
    -DBUILD_opencv_flann=ON
    -DBUILD_opencv_highgui=ON
    -DBUILD_opencv_imgcodecs=ON
    -DBUILD_opencv_imgproc=ON
    -DBUILD_opencv_java_bindings_generator=OFF
    -DBUILD_opencv_js=OFF
    -DBUILD_opencv_js_bindings_generator=OFF
    -DBUILD_opencv_ml=OFF
    -DBUILD_opencv_objc_bindings_generator=OFF
    -DBUILD_opencv_objdetect=ON
    -DBUILD_opencv_photo=ON
    -DBUILD_opencv_python3=OFF
    -DBUILD_opencv_python_bindings_generator=OFF
    -DBUILD_opencv_python_tests=OFF
    -DOPENCV_PYTHON_SKIP_DETECTION=ON
    -DBUILD_opencv_stitching=ON
    -DBUILD_opencv_ts=OFF
    -DBUILD_opencv_video=OFF
    -DBUILD_opencv_videoio=OFF
    -DBUILD_opencv_world=OFF
    -DWITH_1394=ON
    -DWITH_ADE=OFF
    -DWITH_ARAVIS=OFF
    -DWITH_AVIF=OFF
    -DWITH_CANN=OFF
    -DWITH_CLP=OFF
    -DWITH_CUDA=OFF
    -DWITH_EIGEN=OFF
    -DWITH_FFMPEG=OFF
    -DWITH_FLATBUFFERS=OFF
    -DWITH_FREETYPE=OFF
    -DWITH_GDAL=OFF
    -DWITH_GDCM=OFF
    -DWITH_GPHOTO2=OFF
    -DWITH_GSTREAMER=OFF
    -DWITH_GTK=OFF
    -DWITH_GTK_2_X=OFF
    -DWITH_HALIDE=OFF
    -DWITH_HPX=OFF
    -DWITH_IMGCODEC_HDR=ON
    -DWITH_IMGCODEC_PFM=ON
    -DWITH_IMGCODEC_PXM=ON
    -DWITH_IMGCODEC_SUNRASTER=ON
    -DWITH_IPP=OFF
    -DWITH_ITT=OFF
    -DWITH_JASPER=OFF
    -DWITH_JPEG=OFF
    -DWITH_LAPACK=OFF
    -DWITH_LIBREALSENSE=OFF
    -DWITH_MFX=OFF
    -DWITH_OAK=OFF
    -DWITH_OBSENSOR=OFF
    -DWITH_ONNX=OFF
    -DWITH_OPENCL=OFF
    -DWITH_OPENCLAMDBLAS=OFF
    -DWITH_OPENCLAMDFFT=OFF
    -DWITH_OPENCL_SVM=OFF
    -DWITH_OPENEXR=OFF
    -DWITH_OPENGL=OFF
    -DWITH_OPENJPEG=OFF
    -DWITH_OPENMP=OFF
    -DWITH_OPENNI=OFF
    -DWITH_OPENNI2=OFF
    -DWITH_OPENVINO=OFF
    -DWITH_OPENVX=OFF
    -DWITH_PLAIDML=OFF
    -DWITH_PNG=ON
    -DWITH_PROTOBUF=OFF
    -DWITH_PTHREADS_PF=ON
    -DWITH_PVAPI=OFF
    -DWITH_QT=OFF
    -DWITH_QUIRC=OFF
    -DWITH_SPNG=OFF
    -DWITH_TBB=OFF
    -DWITH_TIFF=ON
    -DWITH_TIMVX=OFF
    -DWITH_UEYE=OFF
    -DWITH_V4L=OFF
    -DWITH_VA=OFF
    -DWITH_VA_INTEL=OFF
    -DWITH_VTK=OFF
    -DWITH_VULKAN=OFF
    -DWITH_WAYLAND=OFF
    -DWITH_WEBNN=OFF
    -DWITH_WEBP=OFF
    -DWITH_XIMEA=OFF
    -DWITH_XINE=OFF
    LOG_CONFIGURE ${EXT_BUILD_QUIET}
    LOG_BUILD ${EXT_BUILD_QUIET}
    LOG_INSTALL ${EXT_BUILD_QUIET}
    LOG_OUTPUT_ON_FAILURE ${EXT_BUILD_QUIET}
    STEP_TARGETS install
    )

  TargetInstallDeps(OPENCV OPENCV_DEPENDS)

  # Copy the license into position in CMAKE_BUNDLE_INSTALL_PREFIX
  bext_install_license(
    "${CMAKE_CURRENT_SOURCE_DIR}/opencv/LICENSE"
    "${DOC_LICENSE_DIR}/opencv.txt"
    NAME "OpenCV")

endif (ENABLE_OPENCV)

# Local Variables:
# tab-width: 8
# mode: cmake
# indent-tabs-mode: t
# End:
# ex: shiftwidth=2 tabstop=8
