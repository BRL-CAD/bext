# Copyright (c) 2026 United States Government as represented by
# the U.S. Army Research Laboratory.
# SPDX-License-Identifier: BSD-2-Clause

include(CheckCSourceCompiles)
include(CMakePushCheckState)

function(bext_check_image_codec result includes libraries definitions source)
  cmake_push_check_state(RESET)
  set(CMAKE_REQUIRED_INCLUDES "${includes}")
  set(CMAKE_REQUIRED_LIBRARIES "${libraries}")
  set(CMAKE_REQUIRED_DEFINITIONS "${definitions}")
  set(CMAKE_REQUIRED_QUIET TRUE)
  set(CMAKE_TRY_COMPILE_TARGET_TYPE EXECUTABLE)
  # Recheck when a library or its headers have been replaced in place.
  unset(_bext_codec_links CACHE)
  check_c_source_compiles("${source}" _bext_codec_links)
  set(${result} "${_bext_codec_links}" PARENT_SCOPE)
  unset(_bext_codec_links CACHE)
  cmake_pop_check_state()
endfunction()
