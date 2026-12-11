bext_package(openvdb OUTPUT install GROUPS BRLCAD)

bext_sbom_component("openvdb/openvdb"
  VERSION "14.0.0"
  REVIEWED_REVISION "ecae2bda85744412b0cd47e1b8e1e4e76beb7b88"
  UPSTREAM_URL "https://github.com/AcademySoftwareFoundation/openvdb"
  PURL_BASE "pkg:github/AcademySoftwareFoundation/openvdb"
  LICENSE "Apache-2.0"
  LICENSE_FILE "./LICENSE"
  LICENSE_SHA256 "a6cba85bc92e0cff7a450b1d873c0eaa2e9fc96bf472df0247a26bec77bf3ff9"
)
