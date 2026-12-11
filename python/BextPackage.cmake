bext_package(python OUTPUT noinstall GROUPS APPLESEED OSPRAY QT)

bext_sbom_component("python/cpython"
  UPSTREAM_URL "https://github.com/python/cpython"
  VERSION "3.15.3"
  PURL "pkg:github/python/cpython@v3.15.3"
  LICENSE "Python-2.0"
  LICENSE_FILE "LICENSE"
  LICENSE_SHA256 "db693914a7f6d42f1d3e09c10eda1482e5d94ed4c70a769476ae8d722a9be1ce"
  PURPOSE "APPLICATION"
  SCOPE "BUILD"
)

bext_sbom_component("python/zlib-ng"
  UPSTREAM_URL "https://github.com/zlib-ng/zlib-ng"
  VERSION "2.2.5"
  PURL "pkg:github/zlib-ng/zlib-ng@2.2.5"
  LICENSE "Zlib"
  LICENSE_FILE "LICENSE.md"
  LICENSE_SHA256 "6c9f0d975b41afaa34d22f55bb8986ce69e5cb7ad327cb2b28820cd425edf5ee"
  PURPOSE "LIBRARY"
  SCOPE "BUILD"
)
