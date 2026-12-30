bext_package(python OUTPUT noinstall GROUPS APPLESEED BRLCAD OSPRAY QT)

bext_sbom_component("python/cpython"
  UPSTREAM_URL "https://github.com/python/cpython"
  VERSION "3.15.3"
  PURL "pkg:github/python/cpython@v3.15.3"
  LICENSE "Python-2.0"
  LICENSE_FILE "./LICENSE"
  LICENSE_SHA256 "b0e25a78cffb43f4d92de8b61ccfa1f1f98ecbc22330b54b5251e7b6ba010231"
  PURPOSE "APPLICATION"
  SCOPE "BUILD"
)
