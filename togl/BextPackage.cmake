bext_package(togl OUTPUT install GROUPS TCL
  LEGAL_NAMES
    togl
    tcl3d
)

bext_sbom_component("togl/togl"
  NAME "Togl (Tcl3D)"
  VERSION "1.0.2"
  REVIEWED_REVISION "64a64e0f1847863ae399db71d05a603d7ca9a25338061e2298c9fc873f38a4e5"
  UPSTREAM_URL "https://www.tcl3d.org"
  PURL "pkg:generic/tcl3d-togl@1.0.2"
  LICENSE "LicenseRef-Togl AND BSD-3-Clause"
  LICENSE_NAME "Togl license"
  LICENSE_FILES "@/togl/licenses/togl.txt" "@/togl/licenses/tcl3d.txt"
  LICENSE_SHA256S
    "869e3ce5ffda5217036275eebb6d7066d32a7b4be2021aedbf2ff22bb405dcdb"
    "0896dfb2f19c884369e94680ff69c4ef375654ca7ab451422c774a264c54d6bc"
  LICENSE_COMMENT "Original Togl grant (Tcl-style) plus Paul Obermeier's Tcl3D changes under BSD-3-Clause."
  PURPOSE "LIBRARY"
  SCOPE "RUNTIME"
)
