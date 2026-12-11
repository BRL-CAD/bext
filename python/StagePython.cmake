if(NOT DEFINED SOURCE_DIR OR NOT DEFINED BUILD_DIR OR
    NOT DEFINED INSTALL_DIR OR NOT DEFINED PYTHON_DLL)
  message(FATAL_ERROR
    "SOURCE_DIR, BUILD_DIR, INSTALL_DIR, and PYTHON_DLL are required")
endif()

file(REMOVE_RECURSE "${INSTALL_DIR}")
file(MAKE_DIRECTORY "${INSTALL_DIR}")
file(COPY
  "${SOURCE_DIR}/PCbuild/${BUILD_DIR}/python.exe"
  "${SOURCE_DIR}/PCbuild/${BUILD_DIR}/${PYTHON_DLL}"
  "${SOURCE_DIR}/PCbuild/${BUILD_DIR}/unicodedata.pyd"
  "${SOURCE_DIR}/LICENSE"
  DESTINATION "${INSTALL_DIR}")
file(COPY "${SOURCE_DIR}/Lib/" DESTINATION "${INSTALL_DIR}/Lib"
  PATTERN "__pycache__" EXCLUDE
  PATTERN "*.pyc" EXCLUDE)

foreach(unneeded IN ITEMS ctypes ensurepip idlelib test tkinter turtledemo venv)
  file(REMOVE_RECURSE "${INSTALL_DIR}/Lib/${unneeded}")
endforeach()

execute_process(
  COMMAND "${CMAKE_COMMAND}" -E env
    --unset=PYTHONHOME --unset=PYTHONPATH --unset=PYTHONUSERBASE
    "${INSTALL_DIR}/python.exe" -I -c
    "import argparse, binascii, json, pathlib, re, site, subprocess, sys, sysconfig, unicodedata, zlib; root = pathlib.Path(sys.argv[1]).resolve(); assert sys.flags.ignore_environment; assert sys.flags.no_user_site; assert not site.ENABLE_USER_SITE; assert all(pathlib.Path(p).resolve().is_relative_to(root) for p in sys.path)"
    "${INSTALL_DIR}"
  WORKING_DIRECTORY "${INSTALL_DIR}"
  RESULT_VARIABLE probe_result
  OUTPUT_VARIABLE probe_output
  ERROR_VARIABLE probe_error)
if(NOT probe_result EQUAL 0)
  string(ASCII 10 LF)
  message(FATAL_ERROR
    "Staged Python isolation probe failed (${probe_result})${LF}${probe_output}${probe_error}")
endif()
