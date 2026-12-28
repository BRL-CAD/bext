cmake_minimum_required(VERSION 3.26)
project(IspcStackProbe LANGUAGES CXX)
if(NOT WIN32 OR NOT CMAKE_SIZEOF_VOID_P EQUAL 8)
  message(FATAL_ERROR "This regression checks the Windows x64 stack-probe ABI")
endif()
find_program(ISPC_EXECUTABLE NAMES ispc REQUIRED)
set(ispc_object "${CMAKE_CURRENT_BINARY_DIR}/stack_probe.obj")
add_custom_command(OUTPUT "${ispc_object}"
  COMMAND "${ISPC_EXECUTABLE}" "${CMAKE_CURRENT_SOURCE_DIR}/stack_probe.ispc"
    --target-os=windows --arch=x86-64 --target=sse2-i32x4 -O2 -o "${ispc_object}"
  DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/stack_probe.ispc" "${ISPC_EXECUTABLE}"
  VERBATIM)
add_executable(stack_probe main.cpp "${ispc_object}")
enable_testing()
add_test(NAME ispc_stack_probe COMMAND stack_probe)
set_tests_properties(ispc_stack_probe PROPERTIES TIMEOUT 30)
