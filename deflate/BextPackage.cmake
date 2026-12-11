bext_package(deflate OUTPUT install GROUPS APPLESEED BRLCAD)

bext_sbom_component("deflate/libdeflate"
  UPSTREAM_URL "https://github.com/ebiggers/libdeflate"
  NAME "libdeflate"
  VERSION "1.27"
  PURL "pkg:github/ebiggers/libdeflate@v1.27"
  LICENSE "MIT"
  LICENSE_FILE "COPYING"
  LICENSE_SHA256 "4ad69099cb4374836fd27583d9991e2838cd86b6e4666ab26b2d32582c91e73a"
)
