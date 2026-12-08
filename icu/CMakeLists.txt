# It looks like Windows and OSX have their own solutions for unicode...
if (NOT WIN32 AND NOT APPLE)

  bext_enable(ICU)

  if (ENABLE_ICU)

    bext_package_group(
      NAME icu_cli
      CATEGORY AUXILIARY_TOOL
      PATTERNS
      "(^|/)(bin|sbin|libexec)/(derb|genbrk|genccode|gencfu|gencmn|gencnval|gendict|genrb|gensprep|icu-config|icuinfo|icupkg|makeconv|pkgdata|uconv)([.]exe)?$"
      "(^|/)share/man/man(1|8)/(derb|genbrk|genccode|gencfu|gencmn|gencnval|gendict|genrb|gensprep|icu-config|icuinfo|icupkg|makeconv|pkgdata|uconv)[.](1|8)$"
    )

    # Keep UTF-8 path handling consistent with the Linux and macOS defaults.
    set(ICU_PATCH_FILES
      "${CMAKE_CURRENT_SOURCE_DIR}/icu.patch"
      "${CMAKE_CURRENT_SOURCE_DIR}/icu_gcc13.patch"
      )
    git_submodule_init(icu icu4c/source/configure
      PATCH_FILES ${ICU_PATCH_FILES}
      PATCH_COMMAND_VAR ICU_PATCH_COMMAND)

    RegisterDeps(ICU)

    ExternalProject_Add(ICU_BLD
      URL "${CMAKE_CURRENT_SOURCE_DIR}/icu"
      SOURCE_SUBDIR icu4c/source
      PATCH_COMMAND ${ICU_PATCH_COMMAND}
      BUILD_IN_SOURCE ON
      BUILD_ALWAYS ${EXT_BUILD_ALWAYS} ${LOG_OPTS}
      # ICU needs its build tools to produce the Unicode data library.
      CONFIGURE_COMMAND <SOURCE_DIR>/<SOURCE_SUBDIR>/configure --disable-extras --disable-tests --disable-samples --prefix=${CMAKE_BUNDLE_INSTALL_PREFIX}
      BUILD_COMMAND ${BEXT_MAKE_COMMAND} -j${pcnt}
      INSTALL_COMMAND ${BEXT_MAKE_COMMAND} -j1 install
      LOG_CONFIGURE ${EXT_BUILD_QUIET}
      LOG_BUILD ${EXT_BUILD_QUIET}
      LOG_INSTALL ${EXT_BUILD_QUIET}
      LOG_OUTPUT_ON_FAILURE ${EXT_BUILD_QUIET}
      STEP_TARGETS install
      )

    TargetInstallDeps(ICU ICU_DEPENDS)

    # Copy the license into position in CMAKE_BUNDLE_INSTALL_PREFIX
    bext_install_license(
      "${CMAKE_CURRENT_SOURCE_DIR}/icu/icu4c/LICENSE"
      "${DOC_LICENSE_DIR}/icu.txt"
      NAME "ICU")

  endif (ENABLE_ICU)

endif (NOT WIN32 AND NOT APPLE)

# Local Variables:
# tab-width: 8
# mode: cmake
# indent-tabs-mode: t
# End:
# ex: shiftwidth=2 tabstop=8
