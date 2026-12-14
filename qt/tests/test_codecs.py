"""Codec compatibility and dependency selection across Qt's nested configure."""

from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

SOURCE = Path(__file__).resolve().parents[2]


class QtCodecTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix='qt-codecs-')
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.source = self.root / 'source'
        self.source.mkdir()
        self.build = self.root / 'build'

    def configure(self, body, *options, success=True, build=None):
        (self.source / 'CMakeLists.txt').write_text(
            'cmake_minimum_required(VERSION 3.26)\nproject(codecs C)\n' + body)
        return self.run_command('cmake', '-S', self.source, '-B', build or self.build,
                                *options, success=success)

    def run_command(self, *command, success=True):
        result = subprocess.run(list(map(str, command)), text=True, stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT)
        if success:
            self.assertEqual(result.returncode, 0, result.stdout)
        else:
            self.assertNotEqual(result.returncode, 0, result.stdout)
        return result.stdout

    def patched_zlib_wrapper(self):
        patch = shutil.which('patch')
        if not patch:
            self.skipTest('The patch executable is required')
        qt = self.root / 'qt'
        modules = qt / 'cmake'
        modules.mkdir(parents=True)
        shutil.copyfile(SOURCE / 'qt/tests/fixtures/FindWrapSystemZLIB.cmake',
                        modules / 'FindWrapSystemZLIB.cmake')
        self.run_command(patch, '-p1', '-d', qt, '-i', SOURCE / 'qt/qt_bext_zlib.patch')
        return modules

    @unittest.skipIf(sys.platform == 'win32', 'The Darwin linker flag needs a Unix compiler')
    def test_bundled_zlib_wrapper_propagates_matching_headers(self):
        modules = self.patched_zlib_wrapper()
        provider = self.root / 'zlib'
        provider.mkdir()
        (provider / 'zlib.h').write_text('''#define ZLIB_VERSION "1.3.1"
#define compressBound brl_compressBound
unsigned long compressBound(unsigned long size);
''')
        (provider / 'zlib.c').write_text('''#include <zlib.h>
unsigned long compressBound(unsigned long size) { return size; }
''')
        (provider / 'CMakeLists.txt').write_text('''cmake_minimum_required(VERSION 3.26)
project(prefixed_zlib C)
add_library(codec STATIC zlib.c)
target_include_directories(codec PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}")
set_target_properties(codec PROPERTIES OUTPUT_NAME zlib_brl)
install(TARGETS codec ARCHIVE DESTINATION lib)
install(FILES zlib.h DESTINATION include)
''')
        prefix = self.root / 'prefix'
        provider_build = self.root / 'zlib-build'
        self.run_command('cmake', '-S', provider, '-B', provider_build,
                         f'-DCMAKE_INSTALL_PREFIX={prefix}')
        self.run_command('cmake', '--build', provider_build, '--target', 'install')
        (self.source / 'consumer.c').write_text('''#include <zlib.h>
int main(void) { return compressBound(0) != 0; }
''')
        for apple in ('ON', 'OFF'):
            with self.subTest(apple=apple):
                build = self.root / f'consumer-{apple}'
                self.configure(f'''
set(APPLE {apple})
set(BEXT_ZLIB_LIBRARY_NAME zlib_brl)
set(ZLIB_ROOT "{prefix.as_posix()}")
list(PREPEND CMAKE_MODULE_PATH "{modules.as_posix()}" "{SOURCE.as_posix()}/CMake")
find_package(WrapSystemZLIB REQUIRED)
add_executable(consumer consumer.c)
target_link_directories(consumer PRIVATE "${{ZLIB_ROOT}}/lib")
target_link_libraries(consumer PRIVATE WrapSystemZLIB::WrapSystemZLIB)
''', build=build)
                self.run_command('cmake', '--build', build)

    def test_apple_system_zlib_retains_sdk_link_flag(self):
        self.system_codecs()
        modules = self.patched_zlib_wrapper()
        self.configure(f'''
set(APPLE TRUE)
list(PREPEND CMAKE_MODULE_PATH "{modules.as_posix()}" "{SOURCE.as_posix()}/CMake")
find_package(WrapSystemZLIB REQUIRED)
get_target_property(libraries WrapSystemZLIB::WrapSystemZLIB INTERFACE_LINK_LIBRARIES)
if(NOT libraries STREQUAL "-lz")
  message(FATAL_ERROR "System zlib lost its SDK-relative link flag: ${{libraries}}")
endif()
''')

    def system_codecs(self):
        self.configure('''
find_package(JPEG QUIET)
find_package(PNG QUIET)
file(WRITE "${CMAKE_BINARY_DIR}/available" "${JPEG_FOUND};${PNG_FOUND}")
''')
        if (self.build / 'available').read_text() not in ('TRUE;TRUE', 'TRUE;YES'):
            self.skipTest('System JPEG and PNG development libraries are required')

    def test_system_selection_survives_an_isolated_nested_search(self):
        self.system_codecs()
        selection = '''
find_package(JPEG MODULE REQUIRED)
find_package(PNG MODULE REQUIRED)
file(WRITE "${CMAKE_BINARY_DIR}/selection"
  "${JPEG_INCLUDE_DIR};${JPEG_LIBRARIES};${PNG_PNG_INCLUDE_DIR};${PNG_LIBRARIES}")
'''
        self.configure(f'''
list(PREPEND CMAKE_MODULE_PATH "{SOURCE.as_posix()}/CMake")
{selection}
include("{SOURCE.as_posix()}/qt/qt_dependencies.cmake")
bext_qt_dependency_cache("${{CMAKE_BINARY_DIR}}/codecs.cmake")
''')
        expected = (self.build / 'selection').read_text()
        nested = self.root / 'nested'
        self.configure(f'list(PREPEND CMAKE_MODULE_PATH "{SOURCE.as_posix()}/CMake")\n' + selection,
                       '-C', self.build / 'codecs.cmake',
                       f'-DCMAKE_FIND_ROOT_PATH={self.root / "unavailable"}',
                       '-DCMAKE_FIND_ROOT_PATH_MODE_LIBRARY=ONLY',
                       '-DCMAKE_FIND_ROOT_PATH_MODE_INCLUDE=ONLY', build=nested)
        self.assertEqual((nested / 'selection').read_text(), expected)

    def test_bundled_dependencies_do_not_inherit_system_paths(self):
        self.configure(f'''
include("{SOURCE.as_posix()}/qt/qt_dependencies.cmake")
set(JPEG_LIBRARY "/system/jpeg")
set(PNG_LIBRARY "/system/png")
set(ZLIB_LIBRARY "/system/zlib")
add_custom_target(JPEG_BLD)
add_custom_target(PNG_BLD)
add_custom_target(ZLIB_BLD)
bext_qt_dependency_cache("${{CMAKE_BINARY_DIR}}/codecs.cmake")
''')
        cache = (self.build / 'codecs.cmake').read_text()
        self.assertNotIn('/system/', cache)

    def test_unlinkable_system_codecs_are_rejected(self):
        self.system_codecs()
        library = self.root / 'broken-library'
        library.write_text('This is not a linkable codec library.\n')
        for package in ('JPEG', 'PNG'):
            with self.subTest(package=package):
                self.configure(f'''
list(PREPEND CMAKE_MODULE_PATH "{SOURCE.as_posix()}/CMake")
find_package({package} MODULE QUIET)
if({package}_FOUND)
  message(FATAL_ERROR "Unlinkable codec was accepted")
endif()
''', f'-D{package}_LIBRARY:FILEPATH={library}',
                               build=self.root / package)

    def test_required_unlinkable_codec_fails_configuration(self):
        self.system_codecs()
        library = self.root / 'broken-library'
        library.write_text('This is not a linkable codec library.\n')
        for package in ('JPEG', 'PNG'):
            with self.subTest(package=package):
                self.configure(f'''
list(PREPEND CMAKE_MODULE_PATH "{SOURCE.as_posix()}/CMake")
find_package({package} MODULE REQUIRED)
''', f'-D{package}_LIBRARY:FILEPATH={library}',
                               build=self.root / package, success=False)


if __name__ == '__main__':
    unittest.main()
