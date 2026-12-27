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
