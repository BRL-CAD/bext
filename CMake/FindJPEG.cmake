# Copyright (c) 2026 United States Government as represented by
# the U.S. Army Research Laboratory.
# SPDX-License-Identifier: BSD-2-Clause

include("${CMAKE_ROOT}/Modules/FindJPEG.cmake")
if(JPEG_FOUND)
  include("${CMAKE_CURRENT_LIST_DIR}/CheckImageCodecs.cmake")
  bext_check_image_codec(JPEG_CODEC_USABLE "${JPEG_INCLUDE_DIRS}" "${JPEG_LIBRARIES}" "" [[
    #include <stddef.h>
    #include <stdio.h>
    #include <jpeglib.h>
    int main(void) {
      struct jpeg_error_mgr error;
      struct jpeg_decompress_struct reader;
      struct jpeg_compress_struct writer;
      reader.err = jpeg_std_error(&error);
      jpeg_create_decompress(&reader);
      jpeg_read_header(&reader, TRUE);
      jpeg_calc_output_dimensions(&reader);
      jpeg_start_decompress(&reader);
      jpeg_read_scanlines(&reader, NULL, 0);
      jpeg_finish_decompress(&reader);
      jpeg_destroy_decompress(&reader);
      writer.err = jpeg_std_error(&error);
      jpeg_create_compress(&writer);
      jpeg_set_defaults(&writer);
      jpeg_set_quality(&writer, 0, TRUE);
      jpeg_simple_progression(&writer);
      jpeg_start_compress(&writer, TRUE);
      jpeg_write_scanlines(&writer, NULL, 0);
      jpeg_finish_compress(&writer);
      jpeg_destroy_compress(&writer);
      return 0;
    }
  ]])
else()
  set(JPEG_CODEC_USABLE FALSE)
endif()
find_package_handle_standard_args(JPEG
  REQUIRED_VARS JPEG_LIBRARY JPEG_INCLUDE_DIR JPEG_CODEC_USABLE
  VERSION_VAR JPEG_VERSION)
