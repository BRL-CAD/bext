cmake_minimum_required(VERSION 3.26)
include("${SOURCE_ROOT}/CMake/tests/CMakeTestHelpers.cmake")
if(NOT CMAKE_HOST_WIN32)
  message(FATAL_ERROR "The recursive NMake tool-selection test requires Windows")
endif()
find_program(NMAKE_EXECUTABLE NAMES nmake.exe
  HINTS "$ENV{VCToolsInstallDir}/bin/Hostx64/x64" NO_CACHE REQUIRED)
bext_test_reset("${TEST_ROOT}")
file(COPY "${SOURCE_ROOT}/tcl/tcl/win/nmakehlp.c" DESTINATION "${TEST_ROOT}")
file(WRITE "${TEST_ROOT}/rules.vc" [=[CC = child-cc
cc32 = $(CC)
link32 = link
lib32 = lib
]=])
foreach(pass IN ITEMS first second)
  execute_process(COMMAND "${CMAKE_COMMAND}"
    "-DSourceDirectory=${TEST_ROOT}"
    -P "${SOURCE_ROOT}/CMake/SelectWindowsProbeTools.cmake"
    COMMAND_ERROR_IS_FATAL ANY)
  file(SHA256 "${TEST_ROOT}/rules.vc" rules_${pass})
endforeach()
if(NOT rules_first STREQUAL rules_second)
  message(FATAL_ERROR "Repeated tool selection changed the NMake rules")
endif()
file(WRITE "${TEST_ROOT}/parent.mak" [=[all:
	@"$(MAKE)" /nologo /f child.mak
]=])
file(WRITE "${TEST_ROOT}/child.mak" [=[!include rules.vc
all:
	@echo $(cc32)>observed.txt
	@echo $(link32)>>observed.txt
	@echo $(lib32)>>observed.txt
]=])
execute_process(COMMAND "${CMAKE_COMMAND}" -E env
  BEXT_NMAKE_CC=selected-cc BEXT_NMAKE_LINKER=selected-link
  BEXT_NMAKE_LIBRARIAN=selected-lib
  "${NMAKE_EXECUTABLE}" /nologo /f parent.mak
  CC=parent-cc link32=parent-link lib32=parent-lib
  WORKING_DIRECTORY "${TEST_ROOT}" COMMAND_ERROR_IS_FATAL ANY)
file(STRINGS "${TEST_ROOT}/observed.txt" observed)
set(expected "selected-cc -fuse-ld=lld;selected-link;selected-lib")
if(NOT observed STREQUAL expected)
  message(FATAL_ERROR "Recursive NMake selected unexpected tools: ${observed}")
endif()
message(STATUS "Recursive NMake retained the selected compiler, linker and librarian")
