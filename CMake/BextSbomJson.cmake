include_guard(GLOBAL)

function(_bext_json_escape out value)
  string(REPLACE "\\" "\\\\" value "${value}")
  string(REPLACE "\"" "\\\"" value "${value}")
  string(REPLACE "\n" "\\n" value "${value}")
  string(REPLACE "\r" "\\r" value "${value}")
  string(REPLACE "\t" "\\t" value "${value}")
  # License notices can contain form feeds and other JSON control characters.
  # CMake cannot construct NUL with ASCII; cover its remaining control range.
  foreach(code RANGE 1 31)
    string(ASCII ${code} character)
    string(HEX "${character}" hex)
    string(REPLACE "${character}" "\\u00${hex}" value "${value}")
  endforeach()
  set(${out} "${value}" PARENT_SCOPE)
endfunction()

function(_bext_json_string out value)
  _bext_json_escape(escaped "${value}")
  set(${out} "\"${escaped}\"" PARENT_SCOPE)
endfunction()
