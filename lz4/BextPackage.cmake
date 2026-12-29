bext_package(lz4 OUTPUT install GROUPS APPLESEED)

bext_sbom_component("lz4/lz4"
  UPSTREAM_URL "https://github.com/lz4/lz4"
  LICENSE "BSD-2-Clause AND GPL-2.0-only"
  LICENSE_COMMENT "The upstream repository includes GPL command-line programs. Bext sets LZ4_BUILD_CLI=OFF and builds the BSD-2-Clause library."
  LICENSE_FILE "./LICENSE"
  LICENSE_SHA256 "4bc9c403f6b679cc076dee210e0e21c27b4e8f6d3fb43d85364c76657bfaaac5"
  VERSION "1.11.1"
  PURL "pkg:github/lz4/lz4@v1.11.1"
)
