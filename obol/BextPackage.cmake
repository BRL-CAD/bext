bext_package(obol OUTPUT install GROUPS BRLCAD)

bext_sbom_component("obol/obol"
  NAME "Obol"
  UPSTREAM_URL "https://github.com/starseeker/obol"
  VERSION "2.0.0"
  PURL_BASE "pkg:github/starseeker/obol"
  LICENSE "BSD-3-Clause AND MIT AND ISC AND Zlib AND OFL-1.1"
  LICENSE_FILE "./COPYING"
  LICENSE_SHA256 "5d260b1fdf05b0a7bb94748dd846d1f9f0533def23c164cd3e02b51059824aff"
  REVIEWED_REVISION "8bd92ccc79189e396d6e5f489e3b40124d674c20"
  PURPOSE "LIBRARY"
  SCOPE "RUNTIME"
)
