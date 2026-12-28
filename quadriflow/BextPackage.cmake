bext_package(quadriflow OUTPUT install GROUPS BRLCAD)

bext_sbom_component("quadriflow/QuadriFlow"
  NAME "QuadriFlow"
  UPSTREAM_URL "https://github.com/starseeker/quadriflow.git"
  VERSION "0.1.0"
  PURL_BASE "pkg:github/starseeker/quadriflow"
  LICENSE "LicenseRef-QuadriFlow-BSD-3-Clause-Enhancements"
  LICENSE_NAME "QuadriFlow BSD-3-Clause with enhancement grant"
  LICENSE_FILE "@/quadriflow/licenses/quadriflow.txt"
  LICENSE_SHA256 "14737a4779999eda6fcedaaa1f0d8180369dc9cbe2bdf300171a6fa8b6c44ee8"
  LICENSE_SOURCE_FILE "LICENSE.txt"
  LICENSE_SOURCE_SHA256 "14737a4779999eda6fcedaaa1f0d8180369dc9cbe2bdf300171a6fa8b6c44ee8"
  REVIEWED_REVISION "e813668f90ddb5bd35b83722c6681b66dd166c67"
  PURPOSE "LIBRARY"
  SCOPE "RUNTIME"
)

bext_sbom_subcomponent("quadriflow/QuadriFlow" "src/boykov_kolmogorov_max_flow.hpp"
  NAME "Boykov-Kolmogorov maximum flow"
  UPSTREAM_URL "https://github.com/blender/blender/tree/main/extern/quadriflow/patches"
  PURL_BASE "pkg:github/starseeker/quadriflow"
  PURL_SUBPATH "src/boykov_kolmogorov_max_flow.hpp"
  LICENSE "MIT"
  LICENSE_FILE "licenses/MaxFlow.txt"
  LICENSE_SHA256 "3da8d032ab42ac49dd3123625f95174cd9109b4c65fd5cad2eb3c8d275dc32e1"
  PURPOSE "LIBRARY"
  SCOPE "RUNTIME"
)
