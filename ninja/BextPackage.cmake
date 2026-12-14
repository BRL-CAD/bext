bext_package(ninja OUTPUT noinstall GROUPS APPLESEED OSPRAY)

bext_sbom_component("ninja/ninja"
  UPSTREAM_URL "https://github.com/ninja-build/ninja"
  VERSION "1.13.2"
  PURL "pkg:github/ninja-build/ninja@v1.13.2"
  LICENSE "Apache-2.0"
  LICENSE_FILE "COPYING"
  LICENSE_SHA256 "eb7e9ab9690124c5c9f42bdc81383d886a3dede26345b6ed15bbad7caf81f7ea"
  PURPOSE "APPLICATION"
  SCOPE "BUILD"
)
