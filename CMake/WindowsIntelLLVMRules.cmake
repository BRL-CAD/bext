# Retain a caller's make-rule customization before selecting Intel's tools.
if(BEXT_INTEL_USER_MAKE_RULES_OVERRIDE)
  include("${BEXT_INTEL_USER_MAKE_RULES_OVERRIDE}" RESULT_VARIABLE bext_intel_user_rules)
  # Nested probes use a different source directory, so retain the resolved path.
  set(BEXT_INTEL_USER_MAKE_RULES_OVERRIDE "${bext_intel_user_rules}")
endif()
include("${CMAKE_CURRENT_LIST_DIR}/WindowsIntelLLVM.cmake")
