bext_package(adaptagrams OUTPUT install GROUPS BRLCAD)

bext_sbom_component(adaptagrams/adaptagrams
  UPSTREAM_URL https://github.com/mjwybrow/adaptagrams
  PURL_BASE pkg:github/mjwybrow/adaptagrams
  LICENSE LGPL-2.1-only
  LICENSE_FILE ./cola/LICENSE
  LICENSE_SHA256 c0e69c413441fd76dccceba7eb758ce682bf884a09339b5ed108097fdd8de877
  REVIEWED_REVISION 94fd6a7dad25aa033d6635d03e57b4eb657319b7
  PURPOSE LIBRARY
)
