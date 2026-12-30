bext_package(osmesa OUTPUT install GROUPS BRLCAD)

bext_sbom_component("osmesa/osmesa"
  UPSTREAM_URL "https://github.com/starseeker/osmesa"
  PURL_BASE "pkg:github/starseeker/osmesa"
  LICENSE "MIT AND SGI-B-2.0 AND BSD-3-Clause"
  LICENSE_FILE "@/osmesa/licenses/osmesa.txt"
  LICENSE_SHA256 "127e11279a73e4a5213e549b02a95c07f0d5115e46b19de749a558973dab0923"
  LICENSE_SOURCE_FILE "./LICENSE"
  LICENSE_SOURCE_SHA256 "127e11279a73e4a5213e549b02a95c07f0d5115e46b19de749a558973dab0923"
  REVIEWED_REVISION "c64d7714028ca07654ce6f7ad0a219fca0f49a97"
  LICENSE_COMMENT "The staged Mesa notice declares all three grants represented by the SPDX expression."
  PURPOSE "LIBRARY"
)
