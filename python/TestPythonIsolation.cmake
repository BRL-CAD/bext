cmake_minimum_required(VERSION 3.26)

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

# Probe the launcher's defaults without -I. A normal interpreter would
# honor this invalid home and the foreign module search path.
execute_process(
  COMMAND "${CMAKE_COMMAND}" -E env
    "PYTHONHOME=${CMAKE_CURRENT_BINARY_DIR}/missing-python-home"
    "PYTHONPATH=${CMAKE_CURRENT_BINARY_DIR}"
    "PYTHONUSERBASE=${CMAKE_CURRENT_BINARY_DIR}"
    "${Python3_EXECUTABLE}" -c [=[
import argparse, binascii, json, pathlib, re, site, subprocess, sys, sysconfig, unicodedata, zlib
executable = pathlib.Path(sys.executable).resolve()
root = executable.parent if sys.platform == "win32" else executable.parent.parent
assert pathlib.Path(sys.prefix).resolve() == root, sys.prefix
assert sys.flags.ignore_environment and sys.flags.no_user_site
assert not site.ENABLE_USER_SITE
assert all(pathlib.Path(p).resolve().is_relative_to(root) for p in sys.path if p), sys.path
assert zlib.ZLIBNG_VERSION and zlib.ZLIB_RUNTIME_VERSION == zlib.ZLIB_VERSION
payload = b"private Python"
assert zlib.decompress(zlib.compress(payload)) == payload
assert binascii.crc32(payload) == zlib.crc32(payload)
]=]
  RESULT_VARIABLE probe_result
  ERROR_VARIABLE probe_error)
if(NOT probe_result STREQUAL "0")
  message(FATAL_ERROR "Private Python probe failed (${probe_result}): ${probe_error}")
endif()

execute_process(
  COMMAND "${Python3_EXECUTABLE}" "${CMAKE_CURRENT_LIST_DIR}/TestPythonBootstrap.py"
  RESULT_VARIABLE bootstrap_result
  OUTPUT_VARIABLE bootstrap_output
  ERROR_VARIABLE bootstrap_error)
if(NOT bootstrap_result STREQUAL "0")
  message(FATAL_ERROR "Python bootstrap checks failed (${bootstrap_result}): ${bootstrap_error}")
endif()
message(STATUS "${bootstrap_output}")
