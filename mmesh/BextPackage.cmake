bext_package(mmesh OUTPUT install GROUPS BRLCAD)

bext_sbom_component("mmesh/mmesh"
  UPSTREAM_URL "https://github.com/BRL-CAD/mmesh"
  PURL_BASE "pkg:github/BRL-CAD/mmesh"
  LICENSE "LicenseRef-MMesh-Aggregate"
  LICENSE_NAME "MMesh aggregate license"
  LICENSE_FILE "@/mmesh/licenses/mmesh.txt"
  LICENSE_SHA256 "f2c058d5d4c5dca1e3ec11b158858b3e2b30e6cefdcf9c767050c05e8b6b4d63"
  LICENSE_SOURCE_FILE "./LICENSE"
  LICENSE_SOURCE_SHA256 "f2c058d5d4c5dca1e3ec11b158858b3e2b30e6cefdcf9c767050c05e8b6b4d63"
  REVIEWED_REVISION "123aa029f2baba2b4ee4d24454cfd37dcf5ef00f"
  LICENSE_COMMENT "The majority is zlib-like, while cchash.h has a separate informal grant."
  PURPOSE "LIBRARY"
)
