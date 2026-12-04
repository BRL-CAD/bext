bext_package(adaptagrams OUTPUT install GROUPS BRLCAD)

bext_sbom_component(adaptagrams/adaptagrams
  UPSTREAM_URL https://github.com/mjwybrow/adaptagrams
  PURL_BASE pkg:github/mjwybrow/adaptagrams
  LICENSE LGPL-2.1-only
  LICENSE_FILE ./cola/LICENSE
  LICENSE_SHA256 7fc5f9bc4859627f7e16606c9bac1f3a92c13c41ed4673ec083ad70ed541deca
  REVIEWED_REVISION 840ebcff20dbba36ad03a2160edf7cbaf9859984
  PURPOSE LIBRARY
)
