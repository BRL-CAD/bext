bext_package(expat OUTPUT install GROUPS APPLESEED BRLCAD)

bext_sbom_component("expat/libexpat"
  UPSTREAM_URL "https://github.com/libexpat/libexpat"
  VERSION "2.11.0"
  PURL "pkg:github/libexpat/libexpat@R_2_11_0"
  CPE "cpe:2.3:a:libexpat_project:libexpat:2.11.0:*:*:*:*:*:*:*"
  CPE_STATUS "NVD_EXACT"
  LICENSE "MIT"
  LICENSE_FILE "COPYING"
  LICENSE_SHA256 "73cc92f80889ab23c7287b1a11dd50fdec190c3f26ebe5938c579043817d651e"
)
