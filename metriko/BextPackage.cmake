bext_package(metriko OUTPUT noinstall GROUPS BRLCAD)

bext_sbom_component("metriko/metriko"
  NAME "Metriko"
  UPSTREAM_URL "https://github.com/BRL-CAD/metriko.git"
  VERSION "7932da98f2850924540bbac6fbb6bce736ebb23a"
  PURL_BASE "pkg:github/BRL-CAD/metriko"
  LICENSE "MPL-2.0"
  LICENSE_FILE "./LICENSE"
  LICENSE_SHA256 "4b89d4518bd135ab4ee154a7bce722246b57a98c3d7efc1a09409898160c2bd1"
  REVIEWED_REVISION "7932da98f2850924540bbac6fbb6bce736ebb23a"
  PURPOSE "LIBRARY"
  SCOPE "BUILD"
)
