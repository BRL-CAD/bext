"""Offline regression tests for the tool launchers and CMake selection."""

import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2]


class ToolSelectionTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        (self.root / 'CMakeLists.txt').write_text('''
cmake_minimum_required(VERSION 3.26)
project(tools NONE)
include("@SOURCE@/CMake/Utils.cmake")
include("@SOURCE@/CMake/BextBuildTools.cmake")
set(CMAKE_NOBUNDLE_INSTALL_PREFIX "${CMAKE_BINARY_DIR}/private")
set(BIN_DIR bin)
if(TEST_MINGW)
  set(WIN32 ON)
  set(MSVC OFF)
else()
  set(WIN32 OFF)
endif()
bext_select_build_tool(PYTHON)
bext_select_build_tool(NINJA)
file(WRITE "${CMAKE_BINARY_DIR}/result" "${Python3_EXECUTABLE}\\n${NINJA_EXECUTABLE}")
'''.replace('@SOURCE@', SOURCE.as_posix()))

    def configure(self, *options, error=None):
        result = subprocess.run(['cmake', '-S', '.', '-B', 'build', *options],
                                cwd=self.root, text=True, stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT)
        if error:
            self.assertNotEqual(result.returncode, 0)
            self.assertIn(error, result.stdout)
            return
        self.assertEqual(result.returncode, 0, result.stdout)
        return [Path(line) for line in (self.root / 'build/result').read_text().splitlines()]

    def assert_private(self, paths):
        private = (self.root / 'build/private').resolve()
        self.assertEqual(len(paths), 2)
        for path in paths:
            self.assertIn(private, path.resolve().parents)

    def test_private_tools_do_not_replace_user_paths(self):
        system = Path(sys.executable)
        paths = self.configure('-DENABLE_ALL=ON', f'-DPython3_EXECUTABLE={system}',
                               f'-DNINJA_EXECUTABLE={system}')
        self.assert_private(paths)
        self.assertEqual(self.configure('-DENABLE_ALL=OFF'), [system, system])
        self.assert_private(self.configure('-DENABLE_ALL=ON'))
        self.assertEqual(self.configure('-DENABLE_ALL=ON', '-DENABLE_PYTHON=OFF',
                                        '-DENABLE_NINJA=OFF'), [system, system])

    def test_automatic_selection_is_reconsidered(self):
        paths = self.configure('-DCMAKE_DISABLE_FIND_PACKAGE_Python3=ON',
                               '-DNINJA_EXECUTABLE=missing')
        self.assert_private(paths)
        system = Path(sys.executable)
        self.assertEqual(self.configure('-DCMAKE_DISABLE_FIND_PACKAGE_Python3=OFF',
                                        f'-DNINJA_EXECUTABLE={system}'), [system, system])
        self.configure('-DENABLE_NINJA=OFF', '-DNINJA_EXECUTABLE=missing',
                       error='Ninja is required')

    def test_mingw_requires_system_python_even_with_enable_all(self):
        python, _ = self.configure('-DTEST_MINGW=ON', '-DENABLE_ALL=ON',
                                   f'-DPython3_EXECUTABLE={sys.executable}')
        self.assertEqual(python, Path(sys.executable))
        self.configure('-DCMAKE_DISABLE_FIND_PACKAGE_Python3=ON',
                       error='Python 3.8 or newer is required')
        self.configure('-DENABLE_PYTHON=ON', error='requires MSVC')


@unittest.skipUnless(sys.platform.startswith(('linux', 'darwin')), 'POSIX launcher')
class LauncherTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.launcher = self.root / 'bext-cmake.sh'
        shutil.copy2(SOURCE / self.launcher.name, self.launcher)
        (self.root / 'bootstrap').mkdir()
        shutil.copy2(SOURCE / 'bootstrap/CMakeSource.txt', self.root / 'bootstrap')
        # Model a pinned clone and a tiny upstream bootstrap without network
        # access or a full compiler build. Run the actual staging and cache code.
        self.write_tool('git', '''
case "$1" in
    clone)
        for dest do :; done
        mkdir -p "$dest/Source" "$dest/Modules" "$dest/Templates"
        touch "$dest/Source/CMakeVersion.cmake" "$dest/Modules/CMake.cmake"
        cp "$PWD/bootstrap-stub" "$dest/bootstrap"
        ;;
    -C) awk '$1 == "revision" { print $2 }' bootstrap/CMakeSource.txt ;;
    *) exit 1 ;;
esac
''')
        self.write_tool('bootstrap-stub', '''
echo build >> "$BUILD_LOG"
mkdir -p bin
for name in cmake ctest cpack; do
    printf '%s\\n' '#!/bin/sh' 'echo "$@"' > "bin/$name"
    chmod +x "bin/$name"
done
''')
        self.log = self.root / 'builds'

    def write_tool(self, name, script):
        path = self.root / name
        path.write_text('#!/bin/sh\nset -eu\n' + script)
        path.chmod(0o755)

    def launch(self, offline=True):
        env = dict(os.environ, BEXT_BOOTSTRAP_OFFLINE='ON' if offline else 'OFF',
                   PATH=str(self.root) + os.pathsep + os.environ['PATH'],
                   MAKE='true', BUILD_LOG=str(self.log))
        return subprocess.run([self.launcher, '--preset', 'everything'], env=env,
                              cwd=self.root, text=True, capture_output=True)

    def test_offline_cache_and_interrupted_staging(self):
        missing = self.launch()
        self.assertNotEqual(missing.returncode, 0)
        self.assertIn('Offline bootstrap requires', missing.stderr)
        first = self.launch(offline=False)
        self.assertEqual(first.returncode, 0, first.stderr)
        self.assertEqual(first.stdout.strip(), '--preset everything')
        self.assertEqual(self.launch().returncode, 0)
        self.assertEqual(self.log.read_text().splitlines(), ['build'])
        stamp, = self.root.glob('out/bootstrap-tools/*/.bootstrap-revision')
        stamp.unlink()
        self.assertEqual(self.launch().returncode, 0)
        self.assertEqual(self.log.read_text().splitlines(), ['build', 'build'])
        self.assertTrue(stamp.exists())

    def test_wrong_revision_is_not_reused(self):
        self.assertEqual(self.launch(offline=False).returncode, 0)
        stamp, = self.root.glob('out/bootstrap-tools/*/.bootstrap-revision')
        stamp.write_text('different revision')
        self.assertEqual(self.launch().returncode, 0)
        self.assertEqual(self.log.read_text().splitlines(), ['build', 'build'])


if __name__ == '__main__':
    unittest.main()
