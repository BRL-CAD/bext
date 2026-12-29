include("${CMAKE_CURRENT_LIST_DIR}/CMakeTestHelpers.cmake")
bext_test_reset("${TEST_ROOT}")
set(prefix "${TEST_ROOT}/prefix")
file(MAKE_DIRECTORY "${prefix}/install" "${prefix}/noinstall/bin")
if(WIN32)
  set(tool "noinstall/bin/bext_supply_chain.exe")
else()
  set(tool "noinstall/bin/bext_supply_chain")
endif()
file(WRITE "${prefix}/${tool}" "")
string(REGEX REPLACE "^noinstall/" "" tool_relative "${tool}")
file(WRITE "${prefix}/noinstall/tracked" "tracked")
file(WRITE "${prefix}/noinstall/unrecorded" "unrecorded")
set(evidence_files
  bext-install-manifest.json bext-noinstall-manifest.json
  bext-install-exclude-manifest.json bext-content-stamp bext.spdx.json
  bext.cdx.json bext-component-manifest.json bext-build-component-manifest.json bext-package-component-manifest.json
  bext-vex-evidence.json bext-vex-report.json bext.build.spdx.json
  bext.build.cdx.json bext.build.conan.spdx.json bext.build.conan.cdx.json
  bext.build.conan.spdx.coverage.json bext.build.conan.cdx.coverage.json
  bext-package-vex-evidence.json bext-package-vex-report.json
  bext-package.build.spdx.json bext-package.build.cdx.json
  bext-package.build.conan.spdx.json bext-package.build.conan.cdx.json
  bext-package.build.conan.spdx.coverage.json
  bext-package.build.conan.cdx.coverage.json)
foreach(name IN LISTS evidence_files)
  file(WRITE "${prefix}/${name}" "{}")
endforeach()
file(WRITE "${prefix}/bext-install-manifest.json" "{\"files\":[]}")
file(WRITE "${prefix}/bext-noinstall-manifest.json"
  "{\"files\":[\"${tool_relative}\",\"tracked\"]}")
file(WRITE "${prefix}/bext.spdx.json"
  "{\"documentNamespace\":\"https://example.invalid/source\"}")
file(WRITE "${prefix}/bext-vex-evidence.json"
  "{\"sourceDocument\":\"https://example.invalid/source\",\"buildId\":\"fixture-build\"}")
file(WRITE "${prefix}/bext-package-vex-evidence.json"
  "{\"sourceDocument\":\"https://example.invalid/source\",\"buildId\":\"package-build\"}")
file(WRITE "${prefix}/bext-package-vex-report.json"
  "{\"vexGenerated\":false,\"buildId\":\"package-build\"}")
set(archive "${TEST_ROOT}/dependencies.tar.gz")

function(package vex_generated expected_success)
  file(WRITE "${prefix}/bext-vex-report.json"
    "{\"vexGenerated\":${vex_generated},\"buildId\":\"fixture-build\"}")
  execute_process(COMMAND "${CMAKE_COMMAND}" "-DBEXT_PACKAGE_ROOT=${prefix}"
    "-DBEXT_PACKAGE_ARCHIVE=${archive}" -P "${SOURCE_ROOT}/CMake/PackageDependencies.cmake"
    RESULT_VARIABLE result ERROR_VARIABLE error)
  if(expected_success AND NOT result EQUAL 0)
    message(FATAL_ERROR "Dependency packaging failed: ${error}")
  elseif(NOT expected_success AND result EQUAL 0)
    message(FATAL_ERROR "Dependency packaging unexpectedly succeeded")
  endif()
  set(package_error "${error}" PARENT_SCOPE)
endfunction()

function(read_archive out)
  execute_process(COMMAND "${CMAKE_COMMAND}" -E tar tf "${archive}"
    OUTPUT_VARIABLE members COMMAND_ERROR_IS_FATAL ANY)
  string(REPLACE "\r\n" "\n" members "${members}")
  set(${out} "${members}" PARENT_SCOPE)
endfunction()

package(false TRUE)
read_archive(members)
foreach(name bext-vex-evidence.json bext.build.cdx.json bext-component-manifest.json
    bext.spdx.json bext.cdx.json bext-install-exclude-manifest.json bext-content-stamp
    bext-package.build.spdx.json bext-package-component-manifest.json)
  bext_test_require_contains("${members}" "${name}\n" "Dependency archive")
endforeach()
bext_test_require_not_contains("${members}" "bext.openvex.json" "Unreviewed dependency archive")
bext_test_require_contains("${members}" "noinstall/tracked\n" "Recorded noinstall output")
bext_test_require_not_contains("${members}" "noinstall/unrecorded" "Unrecorded noinstall output")

package(true FALSE)
if(EXISTS "${archive}")
  message(FATAL_ERROR "Failed VEX packaging left an archive")
endif()
file(WRITE "${prefix}/bext.openvex.json" "{}")
package(true TRUE)
file(REMOVE "${prefix}/bext-vex-evidence.json")
package(true FALSE)
if(EXISTS "${archive}")
  message(FATAL_ERROR "Missing evidence left an archive")
endif()
file(WRITE "${prefix}/bext-vex-evidence.json"
  "{\"sourceDocument\":\"https://example.invalid/source\",\"buildId\":\"fixture-build\"}")
file(REMOVE "${prefix}/bext.openvex.json")

package(false TRUE)
file(WRITE "${prefix}/bext.spdx.json"
  "{\"documentNamespace\":\"https://example.invalid/new-source\"}")
package(false FALSE)
bext_test_require_contains("${package_error}" "rerun bext_finalize" "Changed source inventory")
if(EXISTS "${archive}")
  message(FATAL_ERROR "Changed source inventory left an archive")
endif()

file(WRITE "${prefix}/bext.spdx.json"
  "{\"documentNamespace\":\"https://example.invalid/source\"}")
file(WRITE "${prefix}/install/owned" "owned")
file(WRITE "${prefix}/install/unrecorded" "unrecorded")
file(WRITE "${prefix}/bext-install-manifest.json" "{\"files\":[\"owned\"]}")
package(false TRUE)
read_archive(members)
bext_test_require_contains("${members}" "install/owned\n" "Recorded install output")
bext_test_require_not_contains("${members}" "install/unrecorded" "Unrecorded install output")

# A reusable dependency archive must retain build inputs even though BRL-CAD
# excludes them when it installs its runtime product.
file(MAKE_DIRECTORY "${prefix}/install/bin" "${prefix}/install/include")
file(WRITE "${prefix}/install/bin/moc.exe" "Qt build tool")
file(WRITE "${prefix}/install/include/dependency.h" "header")
file(WRITE "${prefix}/noinstall/bin/win_bison.exe" "parser generator")
file(WRITE "${prefix}/bext-install-manifest.json"
  "{\"files\":[\"owned\",\"bin/moc.exe\",\"include/dependency.h\"]}")
file(WRITE "${prefix}/bext-noinstall-manifest.json"
  "{\"files\":[\"${tool_relative}\",\"tracked\",\"bin/win_bison.exe\"]}")
file(WRITE "${prefix}/bext-install-exclude-manifest.json"
  "{\"files\":[\"bin/moc.exe\",\"include/dependency.h\"]}")
package(false TRUE)
read_archive(members)
foreach(path install/bin/moc.exe install/include/dependency.h noinstall/bin/win_bison.exe)
  bext_test_require_contains("${members}" "${path}\n" "Build-support dependency archive")
endforeach()

function(write_manifest tree)
  set(paths ${ARGN})
  if(tree STREQUAL "noinstall")
    list(PREPEND paths "${tool_relative}")
  endif()
  list(JOIN paths "\",\"" paths)
  file(WRITE "${prefix}/bext-${tree}-manifest.json" "{\"files\":[\"${paths}\"]}")
endfunction()

set(recorded_paths include/LIEF/PE/Binary.h include/eigen3/Eigen/LU ab/owned)
foreach(tree install noinstall)
  foreach(path IN LISTS recorded_paths)
    file(WRITE "${prefix}/${tree}/${path}" "${path}")
  endforeach()
  write_manifest(${tree} ${recorded_paths})
endforeach()
package(false TRUE)
read_archive(members)
foreach(tree install noinstall)
  foreach(path IN LISTS recorded_paths)
    bext_test_require_contains("${members}" "${tree}/${path}\n" "Two-character archive paths")
  endforeach()
endforeach()

if(UNIX)
  set(framework lib/QtConcurrent.framework)
  set(framework_header "${framework}/Versions/A/Headers/QtConcurrent.h")
  set(framework_links "${framework}/Versions/Current" "${framework}/Headers")
  set(link_targets A Versions/Current/Headers)
  foreach(tree install noinstall)
    file(WRITE "${prefix}/${tree}/${framework_header}" "framework header")
    file(WRITE "${prefix}/${tree}/${framework}/Versions/A/Headers/unrecorded.h" "unrecorded")
    foreach(link target IN ZIP_LISTS framework_links link_targets)
      file(CREATE_LINK "${target}" "${prefix}/${tree}/${link}" SYMBOLIC)
    endforeach()
    file(CREATE_LINK "tracked" "${prefix}/${tree}/file-link" SYMBOLIC)
    file(WRITE "${prefix}/${tree}/tracked" "tracked")
    write_manifest(${tree} ${recorded_paths} ${framework_header} ${framework_links}
      file-link tracked)
  endforeach()
  package(false TRUE)
  read_archive(members)
  bext_test_require_not_contains("${members}" "unrecorded.h" "Unrecorded framework output")
  set(extracted "${TEST_ROOT}/extracted")
  file(MAKE_DIRECTORY "${extracted}")
  execute_process(COMMAND "${CMAKE_COMMAND}" -E tar xfz "${archive}"
    WORKING_DIRECTORY "${extracted}" COMMAND_ERROR_IS_FATAL ANY)
  foreach(tree install noinstall)
    foreach(link target IN ZIP_LISTS framework_links link_targets)
      set(path "${extracted}/${tree}/${link}")
      if(NOT IS_SYMLINK "${path}")
        message(FATAL_ERROR "Archive did not preserve framework symlink: ${tree}/${link}")
      endif()
      file(READ_SYMLINK "${path}" actual_target)
      if(NOT actual_target STREQUAL target)
        message(FATAL_ERROR "Archive changed framework symlink target: ${actual_target}")
      endif()
    endforeach()
    if(NOT IS_SYMLINK "${extracted}/${tree}/file-link")
      message(FATAL_ERROR "Archive did not preserve file symlink: ${tree}/file-link")
    endif()
    file(READ "${extracted}/${tree}/${framework}/Headers/QtConcurrent.h" header)
    if(NOT header STREQUAL "framework header")
      message(FATAL_ERROR "Archived framework header is unreadable through its symlinks")
    endif()
  endforeach()
endif()

file(WRITE "${prefix}/outside" "outside")
foreach(tree install noinstall)
  write_manifest(install ${recorded_paths})
  write_manifest(noinstall ${recorded_paths})
  file(MAKE_DIRECTORY "${prefix}/${tree}/directory")
  file(WRITE "${prefix}/${tree}/tracked" "tracked")
  set(invalid_paths missing directory ../outside "${prefix}/outside" ab/../tracked)
  if(UNIX)
    file(CREATE_LINK "missing" "${prefix}/${tree}/dangling-link" SYMBOLIC)
    list(APPEND invalid_paths dangling-link)
  endif()
  foreach(path IN LISTS invalid_paths)
    write_manifest(${tree} "${path}")
    package(false FALSE)
    bext_test_require_contains("${package_error}" "Invalid or missing" "Invalid archive member")
    bext_test_require_contains("${package_error}" "${path}" "Invalid archive member path")
    if(EXISTS "${archive}")
      message(FATAL_ERROR "Invalid archive member left an archive: ${tree}/${path}")
    endif()
  endforeach()
endforeach()
