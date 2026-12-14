bext_package(openqmc OUTPUT install GROUPS BRLCAD)

bext_sbom_component("openqmc/OpenQMC"
  NAME "OpenQMC"
  UPSTREAM_URL "https://github.com/AcademySoftwareFoundation/openqmc"
  VERSION "0.7.1"
  PURL "pkg:github/AcademySoftwareFoundation/openqmc@v0.7.1"
  LICENSE "Apache-2.0"
  LICENSE_FILE "./LICENSE"
  LICENSE_SHA256 "c71d239df91726fc519c6eb72d318ec65820627232b2f796219e87dcf35d0ab4"
  REVIEWED_REVISION "72617f52751d53a4ca49f60fd0cb4f5946236f2f"
  PURPOSE "LIBRARY"
  SCOPE "RUNTIME"
)
