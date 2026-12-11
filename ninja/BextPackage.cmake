bext_package(ninja OUTPUT noinstall GROUPS APPLESEED OSPRAY)

bext_sbom_component("ninja/ninja"
  UPSTREAM_URL "https://github.com/ninja-build/ninja"
  VERSION "1.13.2"
  PURL "pkg:github/ninja-build/ninja@v1.13.2"
  LICENSE "Apache-2.0"
  LICENSE_FILE "COPYING"
  LICENSE_SHA256 "815998e44f5c51ab002e0e091f1251672545880af98d7d8e420b0a3361c6f86b"
  PURPOSE "APPLICATION"
  SCOPE "BUILD"
)
