# Copyright (c) 2026 United States Government as represented by
# the U.S. Army Research Laboratory.
# SPDX-License-Identifier: BSD-2-Clause

function(bext_qt_dependency_cache output)
  set(content "# Reuse the system codec selections validated by bext.\n")
  foreach(package IN ITEMS JPEG PNG ZLIB)
    if(TARGET ${package}_BLD)
      continue()
    endif()
    set(variables ${package}_INCLUDE_DIR ${package}_LIBRARY
      ${package}_LIBRARY_RELEASE ${package}_LIBRARY_DEBUG)
    if(package STREQUAL "PNG")
      list(APPEND variables PNG_PNG_INCLUDE_DIR)
    endif()
    foreach(variable IN LISTS variables)
      if(DEFINED ${variable} AND NOT "${${variable}}" STREQUAL "")
        string(APPEND content "set(${variable} [==[${${variable}}]==] CACHE STRING \"\" FORCE)\n")
      endif()
    endforeach()
  endforeach()
  file(WRITE "${output}" "${content}")
endfunction()
