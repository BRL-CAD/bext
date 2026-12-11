bext_package(png OUTPUT install GROUPS APPLESEED BRLCAD TCL)

bext_sbom_component("png/libpng"
  UPSTREAM_URL "https://github.com/pnggroup/libpng"
  NAME "libpng"
  VERSION "1.6.59"
  PURL "pkg:github/pnggroup/libpng@v1.6.59"
  CPE "cpe:2.3:a:libpng:libpng:1.6.59:*:*:*:*:*:*:*"
  CPE_STATUS "NVD_EXACT"
  COPYRIGHT_FILE "@/png/licenses/libpng-copyright.txt"
  COPYRIGHT_SHA256 "68d1f491eaae0a9225a749738a0f65114916fdcce5e22fc06d205cf09d78501b"
  COPYRIGHT_REVIEWED_REVISION "cd952f49f95bb27154ae77dbb103032d95f6e580"
  LICENSE "Libpng-2.0"
  LICENSE_FILE "./LICENSE"
  LICENSE_SHA256 "bdb0a645ea18c60507d0368379b1ac5474b92255fcc2d115e07486a7672ba526"
)
