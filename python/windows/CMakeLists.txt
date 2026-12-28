cmake_minimum_required(VERSION 3.26)
project(BextPython C)

if(NOT WIN32 OR CMAKE_CROSSCOMPILING OR NOT CMAKE_SIZEOF_VOID_P EQUAL 8)
  message(FATAL_ERROR "The Python Windows bootstrap requires a native x64 Windows toolchain")
endif()
include(CheckCSourceCompiles)
check_c_source_compiles("#if !defined(__x86_64__) && !defined(_M_X64)\n#error x64 required\n#endif\nint main(void) { return 0; }"
  PYTHON_WINDOWS_X64)
if(NOT PYTHON_WINDOWS_X64)
  message(FATAL_ERROR "The Python Windows bootstrap requires an x64 compiler")
endif()
foreach(required IN ITEMS CPYTHON_SOURCE_DIR PYTHON_ZLIB_NG_SOURCE_DIR)
  cmake_path(CONVERT "${${required}}" TO_CMAKE_PATH_LIST ${required} NORMALIZE)
  if(NOT IS_DIRECTORY "${${required}}")
    message(FATAL_ERROR "${required} must name an existing source directory")
  endif()
endforeach()

set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)
set(CMAKE_RUNTIME_OUTPUT_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/runtime")

# The pinned Windows projects are authoritative for source and freeze lists.
# Compiler settings come from the selected CMake toolchain.
function(python_project_path output path)
  string(REPLACE "\\" "/" path "${path}")
  cmake_path(ABSOLUTE_PATH path BASE_DIRECTORY "${CPYTHON_SOURCE_DIR}/PCbuild" NORMALIZE)
  set(${output} "${path}" PARENT_SCOPE)
endfunction()

function(python_project_sources output project_name)
  file(READ "${CPYTHON_SOURCE_DIR}/PCbuild/${project_name}.vcxproj" project)
  string(REGEX MATCHALL "<ClCompile Include=\"[^\"]+\"" entries "${project}")
  set(sources)
  foreach(entry IN LISTS entries)
    string(REGEX REPLACE "^<ClCompile Include=\"|\"$" "" source "${entry}")
    python_project_path(source "${source}")
    list(APPEND sources "${source}")
  endforeach()
  if(NOT sources)
    message(FATAL_ERROR "No sources found in ${project_name}.vcxproj")
  endif()
  set(${output} "${sources}" PARENT_SCOPE)
endfunction()

# CPython's pinned Windows configuration requires Windows 10 APIs.
set(python_windows_version 0x0A00)
add_library(python_platform INTERFACE)
# Match CPython's configure default for optimized integer arithmetic.
if(MINGW)
  target_compile_options(python_platform INTERFACE -fno-strict-overflow)
else()
  target_compile_options(python_platform INTERFACE /fp:strict)
endif()
target_compile_definitions(python_platform INTERFACE WIN32 NDEBUG Py_BUILD_CORE
  Py_NO_ENABLE_SHARED _WIN32_WINNT=${python_windows_version}
  WINVER=${python_windows_version} PY_SUPPORT_TIER=0)
target_include_directories(python_platform INTERFACE "${CPYTHON_SOURCE_DIR}/Include"
  "${CPYTHON_SOURCE_DIR}/Include/internal"
  "${CPYTHON_SOURCE_DIR}/Include/internal/mimalloc" "${CPYTHON_SOURCE_DIR}/PC")
target_link_libraries(python_platform INTERFACE version ws2_32 pathcch bcrypt)
set_source_files_properties("${CPYTHON_SOURCE_DIR}/Python/sysmodule.c"
  PROPERTIES COMPILE_DEFINITIONS "VPATH=\"\"")

python_project_sources(freeze_sources _freeze_module)
add_executable(_freeze_module ${freeze_sources})
# Match the unoptimized upstream freeze tool; only its generated output is used.
if(MINGW)
  target_compile_options(_freeze_module PRIVATE -O0)
  target_link_options(_freeze_module PRIVATE -static-libgcc)
else()
  target_compile_options(_freeze_module PRIVATE /Od)
endif()
target_link_libraries(_freeze_module PRIVATE python_platform)

set(frozen_root "${CMAKE_CURRENT_BINARY_DIR}/frozen")
file(MAKE_DIRECTORY "${frozen_root}/Python/frozen_modules")
file(READ "${CPYTHON_SOURCE_DIR}/PCbuild/_freeze_module.vcxproj" freeze_project)
string(REGEX MATCHALL "<(None|GetPath) Include=\"[^\"]+\">[^<]*<ModName>[^<]+</ModName>[^<]*<IntFile>[^<]+</IntFile>[^<]*<OutFile>[^<]+</OutFile>" freeze_entries "${freeze_project}")
set(frozen_headers)
foreach(entry IN LISTS freeze_entries)
  string(REGEX MATCH "Include=\"([^\"]+)\"" unused "${entry}")
  python_project_path(input "${CMAKE_MATCH_1}")
  string(REGEX MATCH "<ModName>([^<]+)</ModName>" unused "${entry}")
  set(module "${CMAKE_MATCH_1}")
  string(REGEX MATCH "<OutFile>[^<]*frozen_modules\\\\([^<]+)</OutFile>" unused "${entry}")
  set(header "${frozen_root}/Python/frozen_modules/${CMAKE_MATCH_1}")
  add_custom_command(OUTPUT "${header}"
    COMMAND _freeze_module "${module}" "${input}" "${header}"
    DEPENDS _freeze_module "${input}" VERBATIM)
  list(APPEND frozen_headers "${header}")
endforeach()
if(NOT frozen_headers)
  message(FATAL_ERROR "No frozen modules found in _freeze_module.vcxproj")
endif()
add_custom_target(frozen_modules DEPENDS ${frozen_headers})

set(ZLIB_COMPAT ON CACHE BOOL "" FORCE)
set(ZLIB_ENABLE_TESTS OFF CACHE BOOL "" FORCE)
set(ZLIBNG_ENABLE_TESTS OFF CACHE BOOL "" FORCE)
set(BUILD_SHARED_LIBS OFF CACHE BOOL "" FORCE)
add_subdirectory("${PYTHON_ZLIB_NG_SOURCE_DIR}" zlib-ng EXCLUDE_FROM_ALL)

python_project_sources(core_sources pythoncore)
# Use HACL's portable implementations; vector implementations need per-file flags.
list(FILTER core_sources EXCLUDE REGEX "_Simd(128|256)\\.c$")
# The static interpreter has no DLL entry point.
list(REMOVE_ITEM core_sources "${CPYTHON_SOURCE_DIR}/PC/dl_nt.c")
add_library(pythoncore STATIC ${core_sources} "${CPYTHON_SOURCE_DIR}/Modules/unicodedata.c")
add_dependencies(pythoncore frozen_modules)
target_include_directories(pythoncore BEFORE PRIVATE "${frozen_root}" "${frozen_root}/Python"
  "${CPYTHON_SOURCE_DIR}/Modules/_hacl/include"
  "${CPYTHON_SOURCE_DIR}/Modules/_hacl" "${CPYTHON_SOURCE_DIR}/Python")
target_compile_definitions(pythoncore PRIVATE Py_BUILD_CORE_BUILTIN _Py_HAVE_ZLIB
  USE_ZLIB_CRC32)
set_source_files_properties("${CPYTHON_SOURCE_DIR}/Modules/getpath.c"
  PROPERTIES COMPILE_DEFINITIONS
    "PREFIX=NULL;EXEC_PREFIX=NULL;VERSION=NULL;VPATH=\"\";PLATLIBDIR=\"DLLs\"")
target_link_libraries(pythoncore PRIVATE python_platform zlib)

add_executable(python "${CPYTHON_SOURCE_DIR}/Programs/python.c")
if(MINGW)
  target_link_options(python PRIVATE -municode -static-libgcc)
endif()
target_link_libraries(python PRIVATE python_platform pythoncore)

install(TARGETS python RUNTIME DESTINATION .)
if(CMAKE_C_COMPILER_ID STREQUAL "IntelLLVM")
  get_filename_component(compiler_directory "${CMAKE_C_COMPILER}" DIRECTORY)
  find_file(intel_math_runtime NAMES libmmd.dll HINTS "${compiler_directory}" NO_CACHE REQUIRED)
  install(FILES "${intel_math_runtime}" DESTINATION .)
endif()
install(FILES "${CPYTHON_SOURCE_DIR}/LICENSE" DESTINATION .)
install(DIRECTORY "${CPYTHON_SOURCE_DIR}/Lib/" DESTINATION Lib
  PATTERN "__pycache__" EXCLUDE PATTERN "*.pyc" EXCLUDE
  PATTERN "ctypes" EXCLUDE PATTERN "ensurepip" EXCLUDE
  PATTERN "idlelib" EXCLUDE PATTERN "test" EXCLUDE
  PATTERN "tkinter" EXCLUDE PATTERN "turtledemo" EXCLUDE PATTERN "venv" EXCLUDE)
