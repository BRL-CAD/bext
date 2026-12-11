bext_package(tinygltf OUTPUT install GROUPS BRLCAD)

bext_sbom_component("tinygltf/tinygltf"
  UPSTREAM_URL "https://github.com/syoyo/tinygltf"
  VERSION "3.1.0"
  PURL "pkg:github/syoyo/tinygltf@v3.1.0"
  LICENSE "MIT"
  LICENSE_FILE "./LICENSE"
  LICENSE_SHA256 "2ae461f8c8b78ed77c14e9c3b7e353ba277e44cb3dbfb5a6d380f76f2ae081a2"
  LICENSE_COMMENT "TinyGLTF v3 is the C implementation rather than the older bundled-header source tree."
  PURPOSE "LIBRARY"
)
