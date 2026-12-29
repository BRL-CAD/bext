cad_enable(KIGUMI "libged")
bext_local_source(KIGUMI kigumi https://github.com/BRL-CAD/kigumi 0c666570fd74486ecf4ac6448217a0628b501317)

if (ENABLE_KIGUMI)
  # The upstream branch lacks one-sided corefinement and the C++17 kernel.
  if (NOT EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/kigumi/bundle.sha256")
    message(FATAL_ERROR "Use the brlcad branch of BRL-CAD/kigumi in kigumi/kigumi")
  endif ()

  RegisterDeps(KIGUMI)
  bext_component_ownership(kigumi "^share/doc/legal/other/kigumi-.*[.]txt$")
  bext_patch_command(KIGUMI_PATCH_COMMAND install.patch)
  ExternalProject_Add(KIGUMI_BLD
    URL "${CMAKE_CURRENT_SOURCE_DIR}/kigumi"
    BUILD_ALWAYS ${EXT_BUILD_ALWAYS} ${LOG_OPTS}
    PATCH_COMMAND ${KIGUMI_PATCH_COMMAND}
    CMAKE_ARGS
    ${BUILD_TYPE_SPECIFIER}
    -DKIGUMI_BUILD_TESTS=OFF
    -DCMAKE_CXX_COMPILER=${CMAKE_CXX_COMPILER}
    -DCMAKE_INSTALL_PREFIX=${CMAKE_BUNDLE_INSTALL_PREFIX}
    -DCMAKE_INSTALL_LIBDIR:PATH=${LIB_DIR}
    LOG_CONFIGURE ${EXT_BUILD_QUIET}
    LOG_BUILD ${EXT_BUILD_QUIET}
    LOG_INSTALL ${EXT_BUILD_QUIET}
    LOG_OUTPUT_ON_FAILURE ${EXT_BUILD_QUIET}
    STEP_TARGETS install
  )
  if (TARGET PATCH_BLD-install)
    ExternalProject_Add_StepDependencies(KIGUMI_BLD patch PATCH_BLD-install)
  endif ()

  bext_install_license("${CMAKE_CURRENT_SOURCE_DIR}/kigumi/LICENSE" "${DOC_LICENSE_DIR}/kigumi.txt" NAME "Kigumi")
  bext_install_license("${CMAKE_CURRENT_SOURCE_DIR}/licenses/detria.txt" "${DOC_LICENSE_DIR}/kigumi-detria.txt" NAME "detria")
  bext_install_license("${CMAKE_CURRENT_SOURCE_DIR}/kigumi/vendor/licenses/Boost.txt" "${DOC_LICENSE_DIR}/kigumi-boost.txt" NAME "Boost")
  foreach(license IN ITEMS LICENSE LICENSE.LGPL LICENSE.GPL)
    bext_install_license("${CMAKE_CURRENT_SOURCE_DIR}/kigumi/vendor/licenses/CGAL/${license}"
      "${DOC_LICENSE_DIR}/kigumi-cgal-${license}.txt" NAME "CGAL")
  endforeach()
endif ()
