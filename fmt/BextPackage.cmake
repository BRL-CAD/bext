bext_package(fmt OUTPUT install GROUPS APPLESEED)

bext_sbom_component("fmt/fmt"
  UPSTREAM_URL "https://github.com/fmtlib/fmt"
  VERSION "12.2.1"
  PURL "pkg:github/fmtlib/fmt@12.2.1"
  LICENSE "MIT"
  LICENSE_FILE "./LICENSE"
  LICENSE_SHA256 "a65fcc5a1095fc33cc37e4fff69366e49d7e92f613558a2b95ed1b70e33758b4"
)
