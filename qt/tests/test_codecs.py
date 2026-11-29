"""Codec compatibility and dependency selection across Qt's nested configure."""

from pathlib import Path
import subprocess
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
        result = subprocess.run(['cmake', '-S', str(self.source), '-B', str(build or self.build),
                                 *map(str, options)], text=True, stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT)
        if success:
            self.assertEqual(result.returncode, 0, result.stdout)
        else:
            self.assertNotEqual(result.returncode, 0, result.stdout)
        return result.stdout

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
