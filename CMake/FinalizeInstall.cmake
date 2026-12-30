cmake_minimum_required(VERSION 3.26)

# Finalize the bundled bext output and publish its file-processing manifest.

foreach(required_var
    BEXT_INSTALL_ROOT
    BEXT_MANIFEST
    BEXT_INSTALL_EXCLUDE_MANIFEST
    BEXT_PACKAGE_GROUPS_FILE
    BEXT_PACKAGE_PROFILE
    BEXT_PACKAGE_LICENSE_POLICY
    BEXT_PACKAGE_FILTER_LARGE_UNUSED
    BEXT_PACKAGE_LARGE_FILE_THRESHOLD_MB
    BEXT_COMPONENT_MANIFEST
    BEXT_COMPONENT_OWNERSHIP_RULES
    BEXT_ACTIVE_COMPONENTS
    BEXT_SBOM_SELECTORS
    BEXT_SBOM
    BEXT_SOURCE_ROOT
    BEXT_BINARY_ROOT
    BEXT_NOINSTALL_ROOT
    BEXT_FINGERPRINT
    BEXT_OWNERSHIP
    BEXT_STRCLEAR
    BEXT_SYSTEM_NAME
    BIN_DIR
    LIB_DIR)
  if (NOT DEFINED ${required_var} OR "${${required_var}}" STREQUAL "")
    message(FATAL_ERROR "${required_var} is required")
  endif ()
endforeach()

if(NOT DEFINED BEXT_BUILD_COMPONENT_MANIFEST)
  set(BEXT_BUILD_COMPONENT_MANIFEST "${BEXT_BINARY_ROOT}/bext-build-component-manifest.json")
endif()

if(NOT BEXT_PACKAGE_PROFILE MATCHES "^(RUNTIME|SDK|COMPLETE)$")
  message(FATAL_ERROR "Invalid BEXT_PACKAGE_PROFILE: ${BEXT_PACKAGE_PROFILE}")
endif()
if(NOT BEXT_PACKAGE_LICENSE_POLICY MATCHES "^(REDISTRIBUTABLE|UNRESTRICTED)$")
  message(FATAL_ERROR
    "Invalid BEXT_PACKAGE_LICENSE_POLICY: ${BEXT_PACKAGE_LICENSE_POLICY}")
endif()
if(NOT BEXT_PACKAGE_LARGE_FILE_THRESHOLD_MB MATCHES "^[0-9]+$")
  message(FATAL_ERROR
    "BEXT_PACKAGE_LARGE_FILE_THRESHOLD_MB must be a nonnegative integer")
endif()
math(EXPR BEXT_PACKAGE_LARGE_FILE_THRESHOLD_BYTES
  "${BEXT_PACKAGE_LARGE_FILE_THRESHOLD_MB} * 1024 * 1024")
include("${BEXT_PACKAGE_GROUPS_FILE}")

function(bext_json_escape outvar value)
  set(escaped "${value}")
  string(REPLACE "\\" "\\\\" escaped "${escaped}")
  string(REPLACE "\"" "\\\"" escaped "${escaped}")
  string(REPLACE "\r" "\\r" escaped "${escaped}")
  string(REPLACE "\n" "\\n" escaped "${escaped}")
  set(${outvar} "${escaped}" PARENT_SCOPE)
endfunction()

function(bext_write_json_array manifest key values)
  set(content "  \"${key}\": [\n")
  set(separator "")
  foreach(value ${${values}})
    bext_json_escape(escaped "${value}")
    string(APPEND content "${separator}    \"${escaped}\"")
    set(separator ",\n")
  endforeach()
  string(APPEND content "\n  ]")
  file(APPEND "${manifest}" "${content}")
endfunction()

function(bext_package_group_decision category size excluded_var reason_var)
  set(excluded FALSE)
  set(reason "retained by ${BEXT_PACKAGE_PROFILE} profile")
  if(category STREQUAL "ALWAYS")
    set(excluded TRUE)
    set(reason "always excluded")
  elseif(category STREQUAL "LICENSE_RESTRICTED")
    if(BEXT_PACKAGE_LICENSE_POLICY STREQUAL "REDISTRIBUTABLE")
      set(excluded TRUE)
      set(reason "excluded by REDISTRIBUTABLE license policy")
    else()
      set(reason "allowed by UNRESTRICTED license policy")
    endif()
  elseif(category STREQUAL "BUILD_TOOL")
    if(BEXT_PACKAGE_PROFILE STREQUAL "RUNTIME")
      set(excluded TRUE)
      set(reason "build tool excluded from RUNTIME profile")
    endif()
  elseif(category STREQUAL "DEVELOPMENT")
    if(BEXT_PACKAGE_PROFILE STREQUAL "RUNTIME")
      set(excluded TRUE)
      set(reason "development file excluded from RUNTIME profile")
    endif()
  elseif(category STREQUAL "AUXILIARY_TOOL")
    if(NOT BEXT_PACKAGE_PROFILE STREQUAL "COMPLETE")
      set(excluded TRUE)
      set(reason "auxiliary tool excluded from ${BEXT_PACKAGE_PROFILE} profile")
    endif()
  elseif(category STREQUAL "TEST")
    if(NOT BEXT_PACKAGE_PROFILE STREQUAL "COMPLETE")
      set(excluded TRUE)
      set(reason "test output excluded from ${BEXT_PACKAGE_PROFILE} profile")
    endif()
  elseif(category STREQUAL "LARGE_UNUSED")
    if(BEXT_PACKAGE_PROFILE STREQUAL "RUNTIME" AND
       BEXT_PACKAGE_FILTER_LARGE_UNUSED AND
       size GREATER_EQUAL BEXT_PACKAGE_LARGE_FILE_THRESHOLD_BYTES)
      set(excluded TRUE)
      set(reason "large unused runtime file meets size threshold")
    elseif(NOT BEXT_PACKAGE_PROFILE STREQUAL "RUNTIME")
      set(reason "large-unused filtering only applies to RUNTIME profile")
    elseif(NOT BEXT_PACKAGE_FILTER_LARGE_UNUSED)
      set(reason "large-unused filtering is disabled")
    else()
      set(reason "file is below the large-file threshold")
    endif()
  else()
    message(FATAL_ERROR "Unknown package group category: ${category}")
  endif()
  set(${excluded_var} "${excluded}" PARENT_SCOPE)
  set(${reason_var} "${reason}" PARENT_SCOPE)
endfunction()

function(bext_installed_file_size relative output_var)
  set(path "${BEXT_INSTALL_ROOT}/${relative}")
  if(IS_SYMLINK "${path}" OR IS_DIRECTORY "${path}")
    set(size 0)
  else()
    file(SIZE "${path}" size)
  endif()
  set(${output_var} "${size}" PARENT_SCOPE)
endfunction()

function(bext_write_file_list outvar filename values)
  set(content "")
  foreach(value ${${values}})
    string(APPEND content "${value}\n")
  endforeach()
  file(WRITE "${filename}" "${content}")
  set(${outvar} "${filename}" PARENT_SCOPE)
endfunction()

function(bext_content_fingerprints outvar root label file_list_var)
  set(file_list "${BEXT_BINARY_ROOT}/CMakeFiles/bext-${label}-fingerprint-files.txt")
  set(output "${BEXT_BINARY_ROOT}/CMakeFiles/bext-${label}-fingerprints.txt")
  bext_write_file_list(file_list "${file_list}" ${file_list_var})
  execute_process(
    COMMAND "${BEXT_FINGERPRINT}"
      --root "${root}" --label "${label}" --files "${file_list}" --output "${output}"
    RESULT_VARIABLE result
  )
  if (NOT result EQUAL 0)
    message(FATAL_ERROR "Unable to fingerprint ${label} files")
  endif ()
  file(READ "${output}" records)
  set(${outvar} "${records}" PARENT_SCOPE)
endfunction()

macro(bext_claim_component_file relative component)
  string(SHA256 ownership_key "${relative}")
  list(APPEND ownership_components_${ownership_key} "${component}")
endmacro()

function(bext_relative_path outvar path)
  file(RELATIVE_PATH relative "${BEXT_INSTALL_ROOT}" "${path}")
  string(REPLACE "\\" "/" relative "${relative}")
  set(${outvar} "${relative}" PARENT_SCOPE)
endfunction()

function(bext_is_skipped path outvar)
  if ("${path}" MATCHES "(^|/)(encodings|man|msgs)(/|$)")
    set(${outvar} TRUE PARENT_SCOPE)
  else ()
    set(${outvar} FALSE PARENT_SCOPE)
  endif ()
endfunction()

function(bext_is_cmake_file path outvar)
  if ("${path}" MATCHES "(Deps|Modules|Version|Targets|Config)\\.cmake$" OR
      "${path}" MATCHES "\\.pc$")
    set(${outvar} TRUE PARENT_SCOPE)
  else ()
    set(${outvar} FALSE PARENT_SCOPE)
  endif ()
endfunction()

function(bext_run_binary_clear files)
  if (NOT files)
    return()
  endif ()

  set(clear_targets
    "${BEXT_SOURCE_ROOT}"
    "${BEXT_BINARY_ROOT}"
    "${BEXT_NOINSTALL_ROOT}"
    "${BEXT_INSTALL_ROOT}"
  )
  set(file_list "${BEXT_BINARY_ROOT}/CMakeFiles/bext-binary-files.txt")
  bext_write_file_list(file_list "${file_list}" files)

  set(command "${BEXT_STRCLEAR}" -p -b -c --files "${file_list}")
  list(APPEND command ${clear_targets})
  execute_process(
    COMMAND ${command}
    RESULT_VARIABLE result
    OUTPUT_VARIABLE output
    ERROR_VARIABLE error
  )
  if (NOT result EQUAL 0)
    message(FATAL_ERROR "strclear binary cleanup failed: ${error}${output}")
  endif ()
endfunction()

function(bext_update_rpath_group files rpath)
  if (NOT files OR NOT BEXT_PLIEF)
    return()
  endif ()

  execute_process(
    COMMAND "${BEXT_PLIEF}" --help
    RESULT_VARIABLE help_result
    OUTPUT_VARIABLE help_output
    ERROR_QUIET
  )
  if (NOT help_result EQUAL 0)
    message(FATAL_ERROR "Unable to query ${BEXT_PLIEF}")
  endif ()

  set(rpath_args --set-rpath "${rpath}")
  if ("${help_output}" MATCHES "--set-rpath-if-needed")
    list(APPEND rpath_args
      --set-rpath-if-needed
      --stale-rpath-prefix "${BEXT_INSTALL_ROOT}"
      --stale-rpath-prefix "${BEXT_BINARY_ROOT}"
    )
    if ("${help_output}" MATCHES "--set-rpath-if-needed-prepend")
      list(APPEND rpath_args --set-rpath-if-needed-prepend)
    endif ()
  endif ()

  if ("${help_output}" MATCHES "--files")
    string(SHA256 key "${rpath}")
    set(file_list "${BEXT_BINARY_ROOT}/CMakeFiles/bext-rpath-${key}.txt")
    bext_write_file_list(file_list "${file_list}" files)
    execute_process(
      COMMAND "${BEXT_PLIEF}" ${rpath_args} --files "${file_list}"
      RESULT_VARIABLE result
      OUTPUT_VARIABLE output
      ERROR_VARIABLE error
    )
    if (NOT result EQUAL 0)
      message(FATAL_ERROR "RPATH update failed: ${error}${output}")
    endif ()
  else ()
    foreach(file ${files})
      execute_process(
        COMMAND "${BEXT_PLIEF}" ${rpath_args} "${file}"
        RESULT_VARIABLE result
        OUTPUT_VARIABLE output
        ERROR_VARIABLE error
      )
      if (NOT result EQUAL 0)
        message(FATAL_ERROR "RPATH update failed for ${file}: ${error}${output}")
      endif ()
    endforeach()
  endif ()
endfunction()

function(bext_run_rpath_update files)
  if("${BEXT_SYSTEM_NAME}" STREQUAL "Darwin")
    set(origin "@loader_path")
  else()
    set(origin "$ORIGIN")
  endif()
  set(groups)
  foreach(path IN LISTS files)
    get_filename_component(directory "${path}" DIRECTORY)
    file(RELATIVE_PATH suffix "${directory}" "${BEXT_INSTALL_ROOT}/${LIB_DIR}")
    if(suffix STREQUAL "")
      set(rpath "${origin}")
    else()
      set(rpath "${origin}/${suffix}")
    endif()
    string(SHA256 key "${rpath}")
    list(APPEND groups "${key}")
    set(rpath_${key} "${rpath}")
    list(APPEND files_${key} "${path}")
  endforeach()
  list(REMOVE_DUPLICATES groups)
  foreach(key IN LISTS groups)
    bext_update_rpath_group("${files_${key}}" "${rpath_${key}}")
  endforeach()
endfunction()

function(bext_run_text_replace files target replacement)
  if (NOT files OR "${target}" STREQUAL "")
    return()
  endif ()

  set(text_paths)
  foreach(relative ${files})
    list(APPEND text_paths "${BEXT_INSTALL_ROOT}/${relative}")
  endforeach()
  set(file_list "${BEXT_BINARY_ROOT}/CMakeFiles/bext-text-files.txt")
  bext_write_file_list(file_list "${file_list}" text_paths)
  execute_process(
    COMMAND "${BEXT_STRCLEAR}" -p --files "${file_list}" "${target}" "${replacement}"
    RESULT_VARIABLE result
    OUTPUT_VARIABLE output
    ERROR_VARIABLE error
  )
  if (NOT result EQUAL 0)
    message(FATAL_ERROR "strclear text replacement failed for ${target}: ${error}${output}")
  endif ()
endfunction()

function(bext_run_component_hooks phase)
  foreach(component IN LISTS active_components)
    include("${BEXT_SOURCE_ROOT}/${component}/${phase}.cmake" OPTIONAL)
  endforeach()
endfunction()

file(STRINGS "${BEXT_ACTIVE_COMPONENTS}" active_components)
message(STATUS "Finalizing bext install bundle")
bext_run_component_hooks(PrepareInstall)

file(MAKE_DIRECTORY "${BEXT_BINARY_ROOT}/CMakeFiles")
file(GLOB_RECURSE install_tree_files
  LIST_DIRECTORIES false
  RELATIVE "${BEXT_INSTALL_ROOT}"
  "${BEXT_INSTALL_ROOT}/*"
)
list(SORT install_tree_files)

# Native install manifests define files installed by this configured build.
# Explicit ownership rules cover files copied by wrapper logic outside those
# native manifests. Anything else may be residue from another configuration;
# retain it on disk, but exclude it from this build's manifest and SBOM.
file(GLOB_RECURSE native_install_manifests
  LIST_DIRECTORIES false
  "${BEXT_BINARY_ROOT}/*/install_manifest.txt"
)
set(installed_files)
set(runtime_noinstall_files)
foreach(native_manifest ${native_install_manifests})
  file(RELATIVE_PATH manifest_relative "${BEXT_BINARY_ROOT}" "${native_manifest}")
  string(REPLACE "\\" "/" manifest_relative "${manifest_relative}")
  string(REGEX REPLACE "/.*$" "" component "${manifest_relative}")
  string(TOLOWER "${component}" component)
  list(FIND active_components "${component}" active_component_index)
  if(active_component_index EQUAL -1)
    continue()
  endif()
  file(STRINGS "${native_manifest}" native_installed_files)
  foreach(installed_path ${native_installed_files})
    file(RELATIVE_PATH noinstall_relative "${BEXT_NOINSTALL_ROOT}" "${installed_path}")
    if(NOT noinstall_relative MATCHES "(^|/)\\.\\.(/|$)" AND EXISTS "${installed_path}")
      list(APPEND runtime_noinstall_files "${noinstall_relative}")
    endif()
    file(RELATIVE_PATH relative "${BEXT_INSTALL_ROOT}" "${installed_path}")
    string(REPLACE "\\" "/" relative "${relative}")
    if(NOT relative MATCHES "(^|/)\\.\\.(/|$)" AND EXISTS "${BEXT_INSTALL_ROOT}/${relative}")
      list(APPEND installed_files "${relative}")
      bext_claim_component_file("${relative}" "${component}")
    endif()
  endforeach()
endforeach()
set(ownership_files "${BEXT_BINARY_ROOT}/CMakeFiles/bext-ownership-files.txt")
set(ownership_matches "${BEXT_BINARY_ROOT}/CMakeFiles/bext-ownership-matches.txt")
bext_write_file_list(ownership_files "${ownership_files}" install_tree_files)
execute_process(
  COMMAND "${BEXT_OWNERSHIP}"
    --files "${ownership_files}"
    --rules "${BEXT_COMPONENT_OWNERSHIP_RULES}"
    --active "${BEXT_ACTIVE_COMPONENTS}"
    --output "${ownership_matches}"
  RESULT_VARIABLE ownership_result
)
if (NOT ownership_result EQUAL 0)
  message(FATAL_ERROR "Unable to match explicit component ownership rules")
endif ()
file(STRINGS "${ownership_matches}" explicit_ownership_records)
foreach(record ${explicit_ownership_records})
  string(FIND "${record}" "|" separator)
  if(separator LESS 1)
    message(FATAL_ERROR "Invalid explicit ownership record: ${record}")
  endif()
  string(SUBSTRING "${record}" 0 ${separator} component)
  math(EXPR relative_start "${separator} + 1")
  string(SUBSTRING "${record}" ${relative_start} -1 relative)
  list(APPEND installed_files "${relative}")
  string(SHA256 ownership_key "${relative}")
  if(NOT explicit_ownership_${ownership_key})
    set(ownership_components_${ownership_key})
    set(explicit_ownership_${ownership_key} TRUE)
  endif()
  bext_claim_component_file("${relative}" "${component}")
endforeach()
list(REMOVE_DUPLICATES installed_files)
list(SORT installed_files)
if(BEXT_WINDOWS_RUNTIME_CONFIG)
  file(READ "${BEXT_WINDOWS_RUNTIME_CONFIG}" runtime_config)
  string(JSON runtime_python GET "${runtime_config}" python)
  string(JSON runtime_inventory GET "${runtime_config}" inventory)
  bext_write_file_list(runtime_inputs
    "${BEXT_BINARY_ROOT}/CMakeFiles/bext-runtime-inputs.txt" installed_files)
  if(EXISTS "${BEXT_NOINSTALL_ROOT}/bin/bext_supply_chain.exe")
    list(APPEND runtime_noinstall_files "bin/bext_supply_chain.exe")
  endif()
  list(REMOVE_DUPLICATES runtime_noinstall_files)
  bext_write_file_list(runtime_noinstall_inputs
    "${BEXT_BINARY_ROOT}/CMakeFiles/bext-runtime-noinstall-inputs.txt" runtime_noinstall_files)
  execute_process(COMMAND "${runtime_python}" "${BEXT_SOURCE_ROOT}/CMake/BundleWindowsRuntime.py"
    --config "${BEXT_WINDOWS_RUNTIME_CONFIG}" --files "${runtime_inputs}"
    --noinstall-files "${runtime_noinstall_inputs}"
    RESULT_VARIABLE runtime_result)
  if(NOT runtime_result STREQUAL "0")
    message(FATAL_ERROR "Unable to bundle Windows runtime dependencies (${runtime_result})")
  endif()
  file(READ "${runtime_inventory}" runtime_content)
  string(JSON runtime_count LENGTH "${runtime_content}" files)
  if(runtime_count GREATER 0)
    math(EXPR runtime_last "${runtime_count} - 1")
    foreach(index RANGE 0 ${runtime_last})
      string(JSON runtime_root GET "${runtime_content}" files ${index} root)
      if(NOT runtime_root STREQUAL "install")
        continue()
      endif()
      string(JSON relative GET "${runtime_content}" files ${index} path)
      string(JSON component GET "${runtime_content}" files ${index} component)
      string(JSON runtime_hash GET "${runtime_content}" files ${index} sha256)
      list(APPEND installed_files "${relative}")
      list(APPEND runtime_paths "${relative}")
      list(APPEND runtime_absolute_paths "${BEXT_INSTALL_ROOT}/${relative}")
      string(SHA256 ownership_key "${relative}")
      set(ownership_components_${ownership_key} "${component}")
      set(runtime_hash_${ownership_key} "${runtime_hash}")
    endforeach()
  endif()
  list(REMOVE_DUPLICATES installed_files)
  list(SORT installed_files)
endif()
set(untracked_install_files ${install_tree_files})
if(installed_files)
  list(REMOVE_ITEM untracked_install_files ${installed_files})
endif()
list(SORT untracked_install_files)
set(untracked_report "${BEXT_BINARY_ROOT}/bext-untracked-install-files.txt")
if(untracked_install_files)
  list(LENGTH untracked_install_files untracked_install_count)
  bext_write_file_list(untracked_report "${untracked_report}" untracked_install_files)
  message(STATUS
    "Excluded ${untracked_install_count} files not recorded by this build's install manifests; see ${untracked_report}")
else()
  file(REMOVE "${untracked_report}")
endif()

list(LENGTH installed_files installed_file_count)
message(STATUS "Classifying ${installed_file_count} installed files")
set(classify_files)
set(skipped_files)
foreach(relative ${installed_files})
  set(path "${BEXT_INSTALL_ROOT}/${relative}")
  if (IS_SYMLINK "${path}")
    list(APPEND skipped_files "${relative}")
    continue()
  endif ()
  bext_is_skipped("${relative}" skipped)
  if (skipped)
    list(APPEND skipped_files "${relative}")
  else ()
    list(APPEND classify_files "${path}")
  endif ()
endforeach()

set(text_files)
set(binary_probe_files)
if (classify_files)
  execute_process(
    COMMAND "${BEXT_STRCLEAR}" --help
    RESULT_VARIABLE strclear_help_result
    OUTPUT_VARIABLE strclear_help
    ERROR_QUIET
  )
  if (NOT strclear_help_result EQUAL 0)
    message(FATAL_ERROR "Unable to query ${BEXT_STRCLEAR}")
  endif ()

  if ("${strclear_help}" MATCHES "--classify" AND "${strclear_help}" MATCHES "--files")
    set(classify_list "${BEXT_BINARY_ROOT}/CMakeFiles/bext-classify-files.txt")
    bext_write_file_list(classify_list "${classify_list}" classify_files)
    execute_process(
      COMMAND "${BEXT_STRCLEAR}" --classify --files "${classify_list}"
      RESULT_VARIABLE classify_result
      OUTPUT_VARIABLE classify_output
      ERROR_VARIABLE classify_error
    )
    if (NOT classify_result EQUAL 0)
      message(FATAL_ERROR "strclear classification failed: ${classify_error}${classify_output}")
    endif ()
    string(REPLACE "\r\n" "\n" classify_output "${classify_output}")
    string(REPLACE "\n" ";" classify_records "${classify_output}")
    foreach(record ${classify_records})
      if ("${record}" STREQUAL "")
        continue()
      endif ()
      string(JSON type ERROR_VARIABLE json_error GET "${record}" type)
      string(JSON path ERROR_VARIABLE path_error GET "${record}" path)
      if (NOT "${json_error}" STREQUAL "NOTFOUND" OR NOT "${path_error}" STREQUAL "NOTFOUND")
        message(FATAL_ERROR "Invalid strclear classification record: ${record}")
      endif ()
      bext_relative_path(relative "${path}")
      if ("${type}" STREQUAL "TEXT")
        list(APPEND text_files "${relative}")
      elseif ("${type}" STREQUAL "BINARY")
        list(APPEND binary_probe_files "${relative}")
      else ()
        message(FATAL_ERROR "Unknown strclear classification: ${type}")
      endif ()
    endforeach()
  else ()
    foreach(path ${classify_files})
      execute_process(
        COMMAND "${BEXT_STRCLEAR}" -B "${path}"
        RESULT_VARIABLE binary_result
        ERROR_QUIET
      )
      bext_relative_path(relative "${path}")
      if (binary_result EQUAL 0)
        list(APPEND binary_probe_files "${relative}")
      elseif (binary_result EQUAL 1)
        list(APPEND text_files "${relative}")
      else ()
        message(FATAL_ERROR "strclear could not classify ${path}")
      endif ()
    endforeach()
  endif ()
endif ()

set(rpath_files)
set(binary_files)
if (binary_probe_files)
  if (BEXT_PLIEF)
    execute_process(
      COMMAND "${BEXT_PLIEF}" --help
      RESULT_VARIABLE plief_help_result
      OUTPUT_VARIABLE plief_help
      ERROR_QUIET
    )
  else ()
    set(plief_help_result 1)
  endif ()

  if (plief_help_result EQUAL 0 AND "${plief_help}" MATCHES "--classify" AND "${plief_help}" MATCHES "--files")
    set(plief_list "${BEXT_BINARY_ROOT}/CMakeFiles/bext-plief-files.txt")
    set(plief_paths)
    foreach(relative ${binary_probe_files})
      list(APPEND plief_paths "${BEXT_INSTALL_ROOT}/${relative}")
    endforeach()
    bext_write_file_list(plief_list "${plief_list}" plief_paths)
    execute_process(
      COMMAND "${BEXT_PLIEF}" --classify --files "${plief_list}"
      RESULT_VARIABLE plief_result
      OUTPUT_VARIABLE plief_output
      ERROR_VARIABLE plief_error
    )
    if (NOT plief_result EQUAL 0)
      message(FATAL_ERROR "plief classification failed: ${plief_error}${plief_output}")
    endif ()
    string(REPLACE "\r\n" "\n" plief_output "${plief_output}")
    string(REPLACE "\n" ";" plief_records "${plief_output}")
    foreach(record ${plief_records})
      if ("${record}" STREQUAL "")
        continue()
      endif ()
      string(JSON type ERROR_VARIABLE json_error GET "${record}" type)
      string(JSON path ERROR_VARIABLE path_error GET "${record}" path)
      if (NOT "${json_error}" STREQUAL "NOTFOUND" OR NOT "${path_error}" STREQUAL "NOTFOUND")
        message(FATAL_ERROR "Invalid plief classification record: ${record}")
      endif ()
      bext_relative_path(relative "${path}")
      if ("${type}" STREQUAL "ELF")
        list(APPEND rpath_files "${relative}")
      elseif ("${type}" STREQUAL "OTHER")
        list(APPEND binary_files "${relative}")
      else ()
        message(FATAL_ERROR "Unknown plief classification: ${type}")
      endif ()
    endforeach()
  else ()
    if ("${BEXT_SYSTEM_NAME}" STREQUAL "Darwin")
      foreach(relative ${binary_probe_files})
        execute_process(
          COMMAND otool -l "${BEXT_INSTALL_ROOT}/${relative}"
          RESULT_VARIABLE otool_result
          OUTPUT_VARIABLE otool_output
          ERROR_QUIET
        )
        if (otool_result EQUAL 0 AND
            NOT "${otool_output}" MATCHES "Archive|not an object")
          list(APPEND rpath_files "${relative}")
        else ()
          list(APPEND binary_files "${relative}")
        endif ()
      endforeach()
    else ()
      list(APPEND binary_files ${binary_probe_files})
    endif ()
  endif ()
else ()
  set(plief_help_result 1)
endif ()

list(SORT text_files)
list(SORT rpath_files)
list(SORT binary_files)
set(cmake_files)
set(plain_text_files)
foreach(relative ${text_files})
  bext_is_cmake_file("${relative}" is_cmake)
  if (is_cmake)
    list(APPEND cmake_files "${relative}")
  else ()
    list(APPEND plain_text_files "${relative}")
  endif ()
endforeach()
list(SORT cmake_files)
list(SORT plain_text_files)
list(LENGTH text_files text_file_count)
list(LENGTH binary_probe_files binary_file_count)
message(STATUS "Classified ${text_file_count} text and ${binary_file_count} binary files")

set(install_excluded_files ${untracked_install_files})
set(package_decision_records)
foreach(relative IN LISTS untracked_install_files)
  bext_installed_file_size("${relative}" file_size)
  list(APPEND package_decision_records
    "${relative}|untracked_install_output|ALWAYS|excluded|not recorded by this build's install manifests|${file_size}")
endforeach()
foreach(relative ${installed_files})
  bext_installed_file_size("${relative}" file_size)
  foreach(group_id IN LISTS BEXT_PACKAGE_GROUP_IDS)
    set(group_name "${BEXT_PACKAGE_GROUP_${group_id}_NAME}")
    set(category "${BEXT_PACKAGE_GROUP_${group_id}_CATEGORY}")
    set(group_matches FALSE)
    foreach(pattern IN LISTS BEXT_PACKAGE_GROUP_${group_id}_PATTERNS)
      if("${relative}" MATCHES "${pattern}")
        set(group_matches TRUE)
        break()
      endif()
    endforeach()
    if(group_matches)
      bext_package_group_decision("${category}" "${file_size}"
        group_excluded group_reason)
      if(group_excluded)
        set(action excluded)
        list(APPEND install_excluded_files "${relative}")
      else()
        set(action retained)
      endif()
      list(APPEND package_decision_records
        "${relative}|${group_name}|${category}|${action}|${group_reason}|${file_size}")
    endif()
  endforeach()
endforeach()
list(REMOVE_DUPLICATES install_excluded_files)
list(SORT install_excluded_files)
list(SORT package_decision_records)

set(large_retained_records)
foreach(relative IN LISTS installed_files)
  list(FIND install_excluded_files "${relative}" excluded_file_index)
  if(excluded_file_index EQUAL -1)
    bext_installed_file_size("${relative}" file_size)
    if(file_size GREATER_EQUAL BEXT_PACKAGE_LARGE_FILE_THRESHOLD_BYTES)
      list(APPEND large_retained_records "${relative}|${file_size}")
    endif()
  endif()
endforeach()
list(SORT large_retained_records)

set(component_records)
set(build_component_records)
set(unowned_files)
set(conflicting_files)
message(STATUS "Attributing ${installed_file_count} installed files to components")
foreach(relative ${installed_files})
  string(SHA256 ownership_key "${relative}")
  set(owners ${ownership_components_${ownership_key}})
  list(REMOVE_DUPLICATES owners)
  list(LENGTH owners owner_count)
  if(owner_count EQUAL 0)
    list(APPEND unowned_files "${relative}")
  elseif(owner_count GREATER 1)
    list(JOIN owners "," owner_text)
    list(APPEND conflicting_files "${relative}: ${owner_text}")
  else()
    list(GET owners 0 component)
    list(APPEND build_component_records "${relative}|${component}")
    if(NOT relative IN_LIST install_excluded_files)
      list(APPEND component_records "${relative}|${component}")
    endif()
  endif()
endforeach()
if(unowned_files OR conflicting_files)
  list(JOIN unowned_files "\n  " unowned_text)
  list(JOIN conflicting_files "\n  " conflicting_text)
  message(FATAL_ERROR
    "Bext component ownership is incomplete or ambiguous.\n"
    "Unowned files:\n  ${unowned_text}\n"
    "Conflicting files:\n  ${conflicting_text}")
endif()
list(SORT component_records)
list(SORT build_component_records)

# Some projects ship source for optional third-party libraries. Record only
# packages selected by their completed configure so downstream installed
# SBOMs do not mistake unused bundled source for code present in the binaries.
include("${BEXT_SBOM_SELECTORS}")
set(selection_components)
set(selected_package_records)
set(selected_build_package_records)
foreach(selector_id IN LISTS BEXT_SBOM_SELECTOR_IDS)
  set(selector_prefix "BEXT_SBOM_SELECTOR_${selector_id}")
  set(component "${${selector_prefix}_COMPONENT}")
  list(FIND active_components "${component}" active_component_index)
  if(active_component_index EQUAL -1)
    continue()
  endif()
  set(selector_script "${${selector_prefix}_SCRIPT}")
  set(selector_function "${${selector_prefix}_FUNCTION}")
  set(selector_cache "${${selector_prefix}_CACHE}")
  set(preserved_selector_cache "${${selector_prefix}_PRESERVED_CACHE}")
  set(selector_arguments "${${selector_prefix}_ARGUMENTS}")
  if(NOT EXISTS "${selector_script}")
    message(FATAL_ERROR "Installed SBOM selector for ${component} is unavailable: ${selector_script}")
  endif()
  if(NOT EXISTS "${selector_cache}")
    set(selector_cache "${preserved_selector_cache}")
  endif()
  if(NOT EXISTS "${selector_cache}")
    message(FATAL_ERROR
      "${component} is active but neither its configure cache nor its preserved "
      "installed SBOM cache is available: ${${selector_prefix}_CACHE}; ${preserved_selector_cache}")
  endif()
  include("${selector_script}")
  if(NOT COMMAND "${selector_function}")
    message(FATAL_ERROR "Installed SBOM selector ${selector_script} does not define ${selector_function}")
  endif()
  list(APPEND selection_components "${component}")
  # Selectors distinguish code in the downstream product from code used only
  # by tools retained in the reusable dependency archive.
  foreach(view IN ITEMS INSTALL PACKAGE)
    set(BEXT_SBOM_PACKAGE_VIEW FALSE)
    if(view STREQUAL "PACKAGE")
      set(BEXT_SBOM_PACKAGE_VIEW TRUE)
    endif()
    unset(selected_packages)
    cmake_language(CALL "${selector_function}" selected_packages "${selector_cache}" ${selector_arguments})
    if(NOT DEFINED selected_packages)
      message(FATAL_ERROR "Installed SBOM selector ${selector_function} did not return a ${view} package list for ${component}")
    endif()
    foreach(spdx_id IN LISTS selected_packages)
      if(BEXT_SBOM_PACKAGE_VIEW)
        list(APPEND selected_build_package_records "${component}|${spdx_id}")
      else()
        list(APPEND selected_package_records "${component}|${spdx_id}")
      endif()
    endforeach()
  endforeach()
endforeach()
unset(BEXT_SBOM_PACKAGE_VIEW)

include("${BEXT_SOURCE_ROOT}/CMake/BextDependencyInventory.cmake")
bext_collect_dependency_inventory("${BEXT_SOURCE_ROOT}")
bext_inventory_package_records(inventory_package_records)
if(BEXT_WINDOWS_RUNTIME_CONFIG)
  include("${BEXT_SOURCE_ROOT}/CMake/BextWindowsRuntime.cmake")
  bext_runtime_package_records(runtime_package_records "${runtime_inventory}")
  foreach(record IN LISTS runtime_package_records)
    string(REPLACE "|" ";" fields "${record}")
    list(GET fields 0 component)
    list(APPEND active_components "${component}")
  endforeach()
  list(APPEND inventory_package_records ${runtime_package_records})
endif()
set(package_records)
set(build_package_records)
foreach(record ${inventory_package_records})
  string(REPLACE "|" ";" record_parts "${record}")
  list(GET record_parts 0 component)
  list(FIND active_components "${component}" active_component_index)
  if(active_component_index EQUAL -1)
    continue()
  endif()
  list(GET record_parts 2 spdx_id)
  list(FIND selection_components "${component}" selection_component_index)
  if(NOT selection_component_index EQUAL -1)
    if("${component}|${spdx_id}" IN_LIST selected_build_package_records)
      list(APPEND build_package_records "${record}")
    endif()
    list(FIND selected_package_records "${component}|${spdx_id}" selected_package_index)
    if(selected_package_index EQUAL -1)
      continue()
    endif()
  else()
    list(APPEND build_package_records "${record}")
  endif()
  list(APPEND package_records "${record}")
endforeach()
list(REMOVE_DUPLICATES package_records)
list(SORT package_records)
list(REMOVE_DUPLICATES build_package_records)
list(SORT build_package_records)

message(STATUS "Normalizing finalized text and binary files")
# Normalize the install prefix first, then replace its enclosing build and
# source roots.  strclear -p preserves the replacement root, so subsequent
# passes also leave already-correct install paths intact.
set(text_paths ${text_files})
if(runtime_paths)
  list(REMOVE_ITEM text_paths ${runtime_paths})
endif()
foreach(clear_target
    "${BEXT_INSTALL_ROOT}"
    "${BEXT_NOINSTALL_ROOT}"
    "${BEXT_BINARY_ROOT}"
    "${BEXT_SOURCE_ROOT}")
  bext_run_text_replace("${text_paths}" "${clear_target}" "${BEXT_INSTALL_ROOT}")
endforeach()

# pkg-config locates metadata through pcfiledir, including after relocation.
foreach(relative IN LISTS text_files)
  if(NOT relative MATCHES "[.]pc$")
    continue()
  endif()
  set(path "${BEXT_INSTALL_ROOT}/${relative}")
  get_filename_component(directory "${path}" DIRECTORY)
  file(RELATIVE_PATH to_root "${directory}" "${BEXT_INSTALL_ROOT}")
  string(REGEX REPLACE "/+$" "" to_root "${to_root}")
  file(READ "${path}" content)
  string(REPLACE "${BEXT_INSTALL_ROOT}" "\${prefix}" content "${content}")
  if(content MATCHES "(^|\n)prefix=")
    string(REGEX REPLACE "(^|\n)prefix=[^\n]*" "\\1prefix=\${pcfiledir}/${to_root}" content "${content}")
  else()
    string(PREPEND content "prefix=\${pcfiledir}/${to_root}\n")
  endif()
  file(WRITE "${path}.tmp" "${content}")
  file(COPY_FILE "${path}.tmp" "${path}" ONLY_IF_DIFFERENT)
  file(REMOVE "${path}.tmp")
endforeach()

# Clear producer paths before writing RPATHs relative to each installed file.
set(all_binary_files ${rpath_files} ${binary_files})
set(binary_paths)
set(rpath_paths)
foreach(relative ${all_binary_files})
  list(APPEND binary_paths "${BEXT_INSTALL_ROOT}/${relative}")
endforeach()
foreach(relative ${rpath_files})
  list(APPEND rpath_paths "${BEXT_INSTALL_ROOT}/${relative}")
endforeach()
set(binary_cleanup_paths ${binary_paths})
if ("${BEXT_SYSTEM_NAME}" STREQUAL "Darwin" AND
    NOT BEXT_PLIEF)
  # Without plief, preserve Mach-O RPATH load commands for BRL-CAD's
  # install_name_tool staging pass.
  set(binary_cleanup_paths)
  foreach(relative ${binary_files})
    list(APPEND binary_cleanup_paths "${BEXT_INSTALL_ROOT}/${relative}")
  endforeach()
endif ()
if(runtime_absolute_paths)
  # Preserve vendor signatures and the hashes recorded with their license evidence.
  list(REMOVE_ITEM binary_cleanup_paths ${runtime_absolute_paths})
endif()
bext_run_binary_clear("${binary_cleanup_paths}")
bext_run_rpath_update("${rpath_paths}")

bext_run_component_hooks(FinalizeInstall)
foreach(relative IN LISTS runtime_paths)
  string(SHA256 key "${relative}")
  file(SHA256 "${BEXT_INSTALL_ROOT}/${relative}" actual_hash)
  if(NOT actual_hash STREQUAL runtime_hash_${key})
    message(FATAL_ERROR "Finalization modified an original runtime file: ${relative}")
  endif()
endforeach()

message(STATUS "Writing finalized install manifests")
file(WRITE "${BEXT_MANIFEST}.tmp" "{\n")
file(APPEND "${BEXT_MANIFEST}.tmp" "  \"schema\": 1,\n")
bext_json_escape(platform "${BEXT_SYSTEM_NAME}")
file(APPEND "${BEXT_MANIFEST}.tmp" "  \"platform\": \"${platform}\",\n")
file(APPEND "${BEXT_MANIFEST}.tmp" "  \"install_root\": \"install\",\n")
file(APPEND "${BEXT_MANIFEST}.tmp" "  \"generated_by\": \"bext\",\n")
# A consumer may reach the bundle through a different alias, or after a move.
# Record the producer's spellings instead of trying to infer them downstream.
file(REAL_PATH "${BEXT_INSTALL_ROOT}" real_install_root)
set(install_prefixes "${BEXT_INSTALL_ROOT}" "${real_install_root}")
list(REMOVE_DUPLICATES install_prefixes)
bext_write_json_array("${BEXT_MANIFEST}.tmp" "install_prefixes" install_prefixes)
file(APPEND "${BEXT_MANIFEST}.tmp" ",\n")
bext_write_json_array("${BEXT_MANIFEST}.tmp" "files" installed_files)
file(APPEND "${BEXT_MANIFEST}.tmp" ",\n")
bext_write_json_array("${BEXT_MANIFEST}.tmp" "rpath" rpath_files)
file(APPEND "${BEXT_MANIFEST}.tmp" ",\n")
bext_write_json_array("${BEXT_MANIFEST}.tmp" "binary" binary_files)
file(APPEND "${BEXT_MANIFEST}.tmp" ",\n")
bext_write_json_array("${BEXT_MANIFEST}.tmp" "cmake" cmake_files)
file(APPEND "${BEXT_MANIFEST}.tmp" ",\n")
bext_write_json_array("${BEXT_MANIFEST}.tmp" "text" plain_text_files)
file(APPEND "${BEXT_MANIFEST}.tmp" "\n}\n")
file(COPY_FILE "${BEXT_MANIFEST}.tmp" "${BEXT_MANIFEST}" ONLY_IF_DIFFERENT)
file(REMOVE "${BEXT_MANIFEST}.tmp")

string(ASCII 34 json_quote)
file(WRITE "${BEXT_INSTALL_EXCLUDE_MANIFEST}.tmp" "{\n")
file(APPEND "${BEXT_INSTALL_EXCLUDE_MANIFEST}.tmp" "  ${json_quote}schema${json_quote}: 2,\n")
file(APPEND "${BEXT_INSTALL_EXCLUDE_MANIFEST}.tmp" "  ${json_quote}platform${json_quote}: ${json_quote}${platform}${json_quote},\n")
file(APPEND "${BEXT_INSTALL_EXCLUDE_MANIFEST}.tmp" "  ${json_quote}install_root${json_quote}: ${json_quote}install${json_quote},\n")
file(APPEND "${BEXT_INSTALL_EXCLUDE_MANIFEST}.tmp" "  ${json_quote}generated_by${json_quote}: ${json_quote}bext${json_quote},\n")
file(APPEND "${BEXT_INSTALL_EXCLUDE_MANIFEST}.tmp" "  ${json_quote}profile${json_quote}: ${json_quote}${BEXT_PACKAGE_PROFILE}${json_quote},\n")
file(APPEND "${BEXT_INSTALL_EXCLUDE_MANIFEST}.tmp" "  ${json_quote}license_policy${json_quote}: ${json_quote}${BEXT_PACKAGE_LICENSE_POLICY}${json_quote},\n")
if(BEXT_PACKAGE_FILTER_LARGE_UNUSED)
  set(filter_large_unused_json true)
else()
  set(filter_large_unused_json false)
endif()
file(APPEND "${BEXT_INSTALL_EXCLUDE_MANIFEST}.tmp" "  ${json_quote}filter_large_unused${json_quote}: ${filter_large_unused_json},\n")
file(APPEND "${BEXT_INSTALL_EXCLUDE_MANIFEST}.tmp" "  ${json_quote}large_file_threshold_mb${json_quote}: ${BEXT_PACKAGE_LARGE_FILE_THRESHOLD_MB},\n")
bext_write_json_array("${BEXT_INSTALL_EXCLUDE_MANIFEST}.tmp" "files" install_excluded_files)
file(APPEND "${BEXT_INSTALL_EXCLUDE_MANIFEST}.tmp" ",\n  ${json_quote}decisions${json_quote}: [\n")
set(separator "")
foreach(record IN LISTS package_decision_records)
  string(REPLACE "|" ";" fields "${record}")
  list(GET fields 0 relative)
  list(GET fields 1 group_name)
  list(GET fields 2 category)
  list(GET fields 3 action)
  list(GET fields 4 reason)
  list(GET fields 5 file_size)
  foreach(field relative group_name category action reason)
    bext_json_escape(${field}_json "${${field}}")
  endforeach()
  file(APPEND "${BEXT_INSTALL_EXCLUDE_MANIFEST}.tmp"
    "${separator}    {${json_quote}path${json_quote}: ${json_quote}${relative_json}${json_quote}, ${json_quote}group${json_quote}: ${json_quote}${group_name_json}${json_quote}, ${json_quote}category${json_quote}: ${json_quote}${category_json}${json_quote}, ${json_quote}action${json_quote}: ${json_quote}${action_json}${json_quote}, ${json_quote}reason${json_quote}: ${json_quote}${reason_json}${json_quote}, ${json_quote}size${json_quote}: ${file_size}}")
  set(separator ",\n")
endforeach()
file(APPEND "${BEXT_INSTALL_EXCLUDE_MANIFEST}.tmp" "\n  ],\n  ${json_quote}large_retained_files${json_quote}: [\n")
set(separator "")
foreach(record IN LISTS large_retained_records)
  string(REPLACE "|" ";" fields "${record}")
  list(GET fields 0 relative)
  list(GET fields 1 file_size)
  bext_json_escape(relative_json "${relative}")
  file(APPEND "${BEXT_INSTALL_EXCLUDE_MANIFEST}.tmp"
    "${separator}    {${json_quote}path${json_quote}: ${json_quote}${relative_json}${json_quote}, ${json_quote}size${json_quote}: ${file_size}}")
  set(separator ",\n")
endforeach()
file(APPEND "${BEXT_INSTALL_EXCLUDE_MANIFEST}.tmp" "\n  ]")
file(APPEND "${BEXT_INSTALL_EXCLUDE_MANIFEST}.tmp" "\n}\n")
file(COPY_FILE "${BEXT_INSTALL_EXCLUDE_MANIFEST}.tmp" "${BEXT_INSTALL_EXCLUDE_MANIFEST}" ONLY_IF_DIFFERENT)
file(REMOVE "${BEXT_INSTALL_EXCLUDE_MANIFEST}.tmp")

function(bext_write_component_manifest manifest component_records package_records)
  file(WRITE "${manifest}.tmp" "{\n")
  file(APPEND "${manifest}.tmp" "  ${json_quote}schema${json_quote}: ${json_quote}https://brlcad.org/schema/bext-component-manifest-v2${json_quote},\n")
  file(APPEND "${manifest}.tmp" "  ${json_quote}platform${json_quote}: ${json_quote}${platform}${json_quote},\n")
  file(APPEND "${manifest}.tmp" "  ${json_quote}install_root${json_quote}: ${json_quote}install${json_quote},\n")
  file(APPEND "${manifest}.tmp" "  ${json_quote}generated_by${json_quote}: ${json_quote}bext${json_quote},\n")
  file(APPEND "${manifest}.tmp" "  ${json_quote}files${json_quote}: [\n")
  set(component_entries "")
  set(component_separator "")
  foreach(record ${component_records})
    string(REPLACE "|" ";" record_parts "${record}")
    list(GET record_parts 0 relative)
    list(GET record_parts 1 component)
    bext_json_escape(relative_json "${relative}")
    bext_json_escape(component_json "${component}")
    string(APPEND component_entries
      "${component_separator}    {${json_quote}path${json_quote}: ${json_quote}${relative_json}${json_quote}, ${json_quote}component${json_quote}: ${json_quote}${component_json}${json_quote}}")
    set(component_separator ",\n")
  endforeach()
  file(APPEND "${manifest}.tmp" "${component_entries}\n  ],\n")
  file(APPEND "${manifest}.tmp" "  ${json_quote}packages${json_quote}: [\n")
  set(package_entries "")
  set(package_separator "")
  foreach(record ${package_records})
    string(REPLACE "|" ";" record_parts "${record}")
    list(GET record_parts 0 component)
    list(GET record_parts 1 id)
    list(GET record_parts 2 spdx_id)
    list(GET record_parts 3 primary)
    bext_inventory_get(package_output "${component}" OUTPUT)
    string(TOLOWER "${primary}" primary)
    bext_json_escape(component_json "${component}")
    bext_json_escape(id_json "${id}")
    bext_json_escape(spdx_id_json "${spdx_id}")
    bext_json_escape(package_output_json "${package_output}")
    string(APPEND package_entries
      "${package_separator}    {${json_quote}component${json_quote}: ${json_quote}${component_json}${json_quote}, ${json_quote}id${json_quote}: ${json_quote}${id_json}${json_quote}, ${json_quote}spdx_id${json_quote}: ${json_quote}${spdx_id_json}${json_quote}, ${json_quote}primary${json_quote}: ${primary}, ${json_quote}output${json_quote}: ${json_quote}${package_output_json}${json_quote}}")
    set(package_separator ",\n")
  endforeach()
  file(APPEND "${manifest}.tmp" "${package_entries}\n  ]\n}\n")
  file(COPY_FILE "${manifest}.tmp" "${manifest}" ONLY_IF_DIFFERENT)
  file(REMOVE "${manifest}.tmp")
endfunction()

bext_write_component_manifest("${BEXT_COMPONENT_MANIFEST}" "${component_records}" "${package_records}")
bext_write_component_manifest("${BEXT_BUILD_COMPONENT_MANIFEST}" "${build_component_records}" "${build_package_records}")

# Existing files are watched by downstream builds.  This list also detects
# additions and removals without changing its timestamp on a no-op build.
file(GLOB_RECURSE noinstall_files
  LIST_DIRECTORIES false
  RELATIVE "${BEXT_NOINSTALL_ROOT}"
  "${BEXT_NOINSTALL_ROOT}/*"
)
list(REMOVE_ITEM noinstall_files "build-stamp")
list(SORT noinstall_files)
set(noinstall_inventory "${BEXT_BINARY_ROOT}/CMakeFiles/bext-noinstall-files.txt")
bext_write_file_list(noinstall_inventory "${noinstall_inventory}" noinstall_files)
file(COPY_FILE "${noinstall_inventory}" "${BEXT_NOINSTALL_ROOT}/build-stamp"
  ONLY_IF_DIFFERENT)

# Finalized binaries and config files may be rewritten on every install even
# when their resulting bytes are unchanged.  Publish one stable dependency for
# downstream builds instead of making them watch every output timestamp.
bext_content_fingerprints(installed_content "${BEXT_INSTALL_ROOT}" "install"
  installed_files)
bext_content_fingerprints(noinstall_content "${BEXT_NOINSTALL_ROOT}" "noinstall"
  noinstall_files)
include("${CMAKE_CURRENT_LIST_DIR}/FinalizeContentStamp.cmake")
message(STATUS "Generated bext install manifest: ${BEXT_MANIFEST}")
message(STATUS "Generated bext install exclusion manifest: ${BEXT_INSTALL_EXCLUDE_MANIFEST}")
message(STATUS "Generated bext component manifest: ${BEXT_COMPONENT_MANIFEST}")
message(STATUS "Generated bext build-support component manifest: ${BEXT_BUILD_COMPONENT_MANIFEST}")
