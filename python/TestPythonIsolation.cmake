if(NOT DEFINED Python3_EXECUTABLE)
  message(FATAL_ERROR "Python3_EXECUTABLE is required")
endif()

file(REAL_PATH "${Python3_EXECUTABLE}" expected_executable)
find_package(Python3 REQUIRED COMPONENTS Interpreter)
file(REAL_PATH "${Python3_EXECUTABLE}" found_executable)
if(NOT found_executable STREQUAL expected_executable)
  message(FATAL_ERROR
    "FindPython3 selected ${found_executable}, expected ${expected_executable}")
endif()

execute_process(
  COMMAND "${Python3_EXECUTABLE}" -c
    "import json, pathlib, site, sys, unicodedata; root = pathlib.Path(sys.executable).resolve().parent; assert sys.flags.ignore_environment; assert sys.flags.no_user_site; assert not site.ENABLE_USER_SITE; assert all(not pathlib.Path(p).is_absolute() or pathlib.Path(p).resolve().is_relative_to(root) for p in sys.path); print(json.dumps({'executable': sys.executable, 'prefix': sys.prefix, 'ignore_environment': sys.flags.ignore_environment, 'no_user_site': sys.flags.no_user_site, 'enable_user_site': site.ENABLE_USER_SITE, 'path': sys.path}, indent=2))"
  RESULT_VARIABLE probe_result
  OUTPUT_VARIABLE probe_output
  ERROR_VARIABLE probe_error)
if(NOT probe_result EQUAL 0)
  message(FATAL_ERROR "Python probe failed (${probe_result}): ${probe_error}")
endif()
message(STATUS "Private Python probe:${probe_output}")
