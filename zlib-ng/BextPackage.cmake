bext_package(zlib-ng OUTPUT install GROUPS APPLESEED BRLCAD OSPRAY QT TCL
  PROVIDERS zlib)

bext_sbom_component("zlib-ng/zlib-ng"
  UPSTREAM_URL "https://github.com/zlib-ng/zlib-ng"
  VERSION "2.2.5"
  PURL "pkg:github/zlib-ng/zlib-ng@2.2.5"
  COPYRIGHT_FILE "@/zlib-ng/licenses/zlib-ng-copyright.txt"
  COPYRIGHT_SHA256 "5e115ddf49fb0194dced3a2f3d8bcb801fcda132de7606d03d20b41266e1c9d6"
  COPYRIGHT_REVIEWED_REVISION "425439062b114a0f6cf625022c41d929c7e879f9"
  LICENSE "Zlib"
  LICENSE_FILE "./LICENSE.md"
  LICENSE_SHA256 "6c9f0d975b41afaa34d22f55bb8986ce69e5cb7ad327cb2b28820cd425edf5ee"
)
