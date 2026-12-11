bext_package(icu OUTPUT install GROUPS APPLESEED)

bext_sbom_component("icu/icu"
  UPSTREAM_URL "https://github.com/unicode-org/icu"
  VERSION "77.1"
  PURL "pkg:github/unicode-org/icu@release-77-1"
  LICENSE "LicenseRef-ICU-77.1-Aggregate"
  LICENSE_NAME "ICU 77.1 aggregate license and third-party notices"
  LICENSE_FILE "@/icu/licenses/icu.txt"
  LICENSE_SHA256 "451167c55c0fa447cc2d5632714f5e3c567fe4f1e1badefab2c1333852198aca"
  LICENSE_SOURCE_FILE "./LICENSE"
  LICENSE_SOURCE_SHA256 "451167c55c0fa447cc2d5632714f5e3c567fe4f1e1badefab2c1333852198aca"
  REVIEWED_REVISION "457157a92aa053e632cc7fcfd0e12f8a943b2d11"
  LICENSE_COMMENT "The primary ICU grant is Unicode-3.0. The aggregate also preserves bundled data, build-tool, and third-party notices that cannot be reduced accurately to one standard SPDX expression."
  PURPOSE "LIBRARY"
)
