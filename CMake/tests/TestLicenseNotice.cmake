if(NOT DEFINED BEXT_SOURCE_DIR)
  message(FATAL_ERROR "BEXT_SOURCE_DIR is required")
endif()

include("${BEXT_SOURCE_DIR}/CMake/Utils.cmake")

set(test_directory "${CMAKE_CURRENT_BINARY_DIR}/license-notice-test")
set(license_source "${test_directory}/LICENSE")
set(patched_output "${test_directory}/patched.txt")
set(unpatched_output "${test_directory}/unpatched.txt")
set(notice_output "${test_directory}/modifications.txt")
set(patch_file "${BEXT_SOURCE_DIR}/zlib/zlib.patch")
set(license_text "Upstream license line one\nUpstream license line two\n")

file(REMOVE_RECURSE "${test_directory}")
file(MAKE_DIRECTORY "${test_directory}")
file(WRITE "${license_source}" "${license_text}")
file(READ "${license_source}" license_text)

execute_process(
  COMMAND git log -1 --format=%cs -- zlib/zlib.patch
  WORKING_DIRECTORY "${BEXT_SOURCE_DIR}"
  RESULT_VARIABLE patch_date_result
  OUTPUT_VARIABLE patch_date
  OUTPUT_STRIP_TRAILING_WHITESPACE
)
if(NOT patch_date_result STREQUAL "0" OR NOT patch_date)
  message(FATAL_ERROR "Could not determine the zlib patch date")
endif()

set_property(DIRECTORY PROPERTY BEXT_REGISTERED_PATCH_FILES
  "${patch_file}" "${patch_file}")
bext_install_license("${license_source}" "${patched_output}" NAME "Test Component")
bext_install_modification_notice("${notice_output}" NAME "Test Component")

string(CONCAT expected_notice
  "BRL-CAD bext modification notice\n"
  "================================\n\n"
  "The source used to build this packaged copy of Test Component\n"
  "differs from the upstream source.  BRL-CAD bext maintains the local changes\n"
  "in the following patches:\n"
  "\n* zlib/zlib.patch (last changed ${patch_date})\n\n")
string(CONCAT expected_license
  "${expected_notice}"
  "The upstream license text follows without modification.\n"
  "-------------------------------------------------------\n\n"
  "${license_text}")

file(READ "${patched_output}" actual_license)
if(NOT actual_license STREQUAL expected_license)
  message(FATAL_ERROR "Patched license notice content is incorrect")
endif()
file(READ "${notice_output}" actual_notice)
if(NOT actual_notice STREQUAL expected_notice)
  message(FATAL_ERROR "Standalone modification notice content is incorrect")
endif()

set_property(DIRECTORY PROPERTY BEXT_REGISTERED_PATCH_FILES "")
bext_install_license("${license_source}" "${unpatched_output}" NAME "Test Component")
bext_install_modification_notice("${notice_output}" NAME "Test Component")
file(READ "${unpatched_output}" actual_unpatched_license)
if(NOT actual_unpatched_license STREQUAL license_text)
  message(FATAL_ERROR "Unpatched license was not copied byte-for-byte")
endif()
if(EXISTS "${notice_output}")
  message(FATAL_ERROR "Stale standalone modification notice was not removed")
endif()

file(REMOVE_RECURSE "${test_directory}")
