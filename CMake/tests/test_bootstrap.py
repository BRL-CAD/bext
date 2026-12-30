"""Offline regression tests for the tool launchers and CMake selection."""

import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2]


def find_windows_powershell():
    executable = shutil.which('powershell.exe')
    if executable or sys.platform != 'win32':
        return executable
    # A strict MSYS2 environment omits Windows PowerShell's directory from PATH.
    windows = os.environ.get('SystemRoot')
    if windows:
        candidate = Path(windows) / 'System32/WindowsPowerShell/v1.0/powershell.exe'
        if candidate.is_file():
            return str(candidate)
    return None


WINDOWS_POWERSHELL = find_windows_powershell()


@unittest.skipUnless(sys.platform == 'win32' and WINDOWS_POWERSHELL,
                     'native Windows PowerShell launcher')
class WindowsLauncherTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        shutil.copy2(SOURCE / 'bext-cmake.ps1', self.root)
        bootstrap = self.root / 'bootstrap'
        bootstrap.mkdir()
        shutil.copy2(SOURCE / 'bootstrap/CMakeSource.txt', bootstrap)
        shutil.copy2(SOURCE / 'bootstrap/InvokeChecked.ps1', bootstrap)
        self.manifest = dict(line.split() for line in
                             (bootstrap / 'CMakeSource.txt').read_text().splitlines())
        source = self.root / f'out/bootstrap-tools/cmake-{self.manifest["version"]}-source/Source'
        source.mkdir(parents=True)
        (source / 'CMakeVersion.cmake').touch()
        (bootstrap / 'BootstrapCMakeWindows.ps1').write_text('''
param($SourceDirectory, $BuildDirectory, $InstallDirectory, $Toolchain, $CompilerExecutable)
throw "Selected toolchain: $Toolchain"
''')
        # Intercept source verification so selection tests need no downloads or compiler.
        (self.root / 'git.cmd').write_text(f'''@echo off
if "%~3"=="ls-tree" (
  echo 160000 commit {"1" * 40}\tninja/ninja
) else if "%~4"=="HEAD" (
  if /i "%~nx2"=="ninja" (echo {"1" * 40}) else (echo {self.manifest["revision"]})
) else (exit /b 1)
''')
        ninja = self.root / 'ninja/ninja'
        ninja.mkdir(parents=True)
        (ninja / 'CMakeLists.txt').touch()

    def launch(self, *arguments, **environment):
        env = dict(os.environ, BEXT_BOOTSTRAP_OFFLINE='ON',
                   PATH=str(self.root) + os.pathsep + os.environ['PATH'])
        for name in ('CC', 'CXX', 'BEXT_BOOTSTRAP_COMPILER'):
            env.pop(name, None)
        env.update(environment)
        return subprocess.run([WINDOWS_POWERSHELL, '-NoProfile', '-ExecutionPolicy',
                               'Bypass', '-File', str(self.root / 'bext-cmake.ps1'),
                               *arguments], cwd=self.root, env=env, text=True,
                              capture_output=True)

    def assert_selected(self, expected, *arguments, **environment):
        result = self.launch(*arguments, **environment)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(f'Selected toolchain: {expected}', result.stderr)

    def test_explicit_compiler_and_environment_selection(self):
        self.assert_selected('MSVC', '--version')
        self.assert_selected('IntelLLVM', '-DCMAKE_CXX_COMPILER:FILEPATH=icx-cl')
        self.assert_selected('IntelLLVM', '--version', CXX='icx-cl.exe')
        self.assert_selected('IntelLLVM', '--version', BEXT_BOOTSTRAP_COMPILER='IntelLLVM')
        self.assert_selected('MSVC', '-DCMAKE_C_COMPILER=cl', CXX='icx-cl')

    def test_build_command_recovers_toolchain_from_cache(self):
        build = self.root / 'build'
        build.mkdir()
        for language, kind in [('CXX', 'FILEPATH'), ('CXX', 'UNINITIALIZED'),
                               ('CXX', 'STRING'), ('C', 'FILEPATH')]:
            with self.subTest(language=language, kind=kind):
                (build / 'CMakeCache.txt').write_text(
                    f'CMAKE_{language}_COMPILER:{kind}=C:/tools/icx-cl.exe\n')
                self.assert_selected('IntelLLVM', '--build', 'build', CXX='cl')

    def test_unsupported_native_compiler_has_no_fallback(self):
        result = self.launch('-DCMAKE_CXX_COMPILER=g++')
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('For MinGW use bext-cmake.sh', result.stderr)
        conflict = self.launch('-DCMAKE_CXX_COMPILER=cl', BEXT_BOOTSTRAP_COMPILER='IntelLLVM')
        self.assertNotEqual(conflict.returncode, 0)
        self.assertIn('conflicts with bootstrap toolchain IntelLLVM', conflict.stderr)

    def test_native_stderr_does_not_replace_exit_status(self):
        git = self.root / 'git.cmd'
        contents = git.read_text()
        git.write_text(contents.replace('@echo off', '@echo off\necho source warning 1>&2'))
        self.assert_selected('IntelLLVM', '--version', BEXT_BOOTSTRAP_COMPILER='IntelLLVM')
        git.write_text('@echo off\necho source failure 1>&2\nexit /b 23\n')
        result = self.launch('--version')
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('Offline bootstrap requires', result.stderr)
        self.assertNotIn('Selected toolchain:', result.stderr)


@unittest.skipUnless(sys.platform == 'win32' and shutil.which('icx-cl'),
                     'initialized Windows Intel compiler environment')
class IntelToolchainTests(unittest.TestCase):
    def test_reconfigure_replaces_saved_binutils_and_preserves_user_rules(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            build = root / 'build'
            rules = root / 'rules.cmake'
            rules.write_text('add_compile_definitions(BEXT_USER_RULES)\n')
            (root / 'probe.cpp').write_text('''
#ifndef BEXT_USER_RULES
#error Caller make rules were not retained
#endif
int probe() { return 0; }
''')
            (root / 'main.cpp').write_text('int probe(); int main() { return probe(); }\n')
            (root / 'CMakeLists.txt').write_text('''
cmake_minimum_required(VERSION 3.26)
project(IntelReuse CXX)
include(CheckCXXSourceCompiles)
unset(USER_RULES_IN_PROBE CACHE)
check_cxx_source_compiles("#ifndef BEXT_USER_RULES\n#error Missing caller rules\n#endif\nint main() { return 0; }"
                         USER_RULES_IN_PROBE)
if(NOT USER_RULES_IN_PROBE)
  message(FATAL_ERROR "Caller make rules were lost in a compiler probe")
endif()
add_library(probe STATIC probe.cpp)
add_executable(consumer main.cpp)
target_link_libraries(consumer PRIVATE probe)
''')

            def run(*arguments):
                result = subprocess.run(arguments, cwd=root, text=True, stdout=subprocess.PIPE,
                                        stderr=subprocess.STDOUT)
                self.assertEqual(result.returncode, 0, result.stdout)

            configure = ['cmake', '-S', str(root), '-B', str(build), '-G', 'Ninja',
                         '-DCMAKE_CXX_COMPILER=icx-cl', '-DCMAKE_BUILD_TYPE=Release',
                         f'-DCMAKE_USER_MAKE_RULES_OVERRIDE={rules.name}',
                         '-DCMAKE_PROJECT_INCLUDE_BEFORE='
                         + (SOURCE / 'CMake/WindowsIntelLLVM.cmake').as_posix()]
            run(*configure)
            # Model compiler information generated before independent tool selection.
            information, = build.glob('CMakeFiles/*/CMakeCXXCompiler.cmake')
            contents = information.read_text()
            for variable in ('AR', 'LINKER'):
                contents, count = re.subn(r'set\(CMAKE_' + variable + r' "[^"]*"\)',
                                          f'set(CMAKE_{variable} "missing-tool.exe")', contents)
                self.assertEqual(count, 1)
            information.write_text(contents)
            run(*configure)
            run('cmake', '--build', str(build), '--parallel', '2')
            run(str(build / 'consumer.exe'))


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
  set(MINGW ON)
else()
  set(WIN32 OFF)
endif()
bext_select_build_tool(PYTHON)
bext_select_build_tool(NINJA)
file(WRITE "${CMAKE_BINARY_DIR}/result" "${Python3_EXECUTABLE}\\n${NINJA_EXECUTABLE}")
'''.replace('@SOURCE@', SOURCE.as_posix()))

    def configure(self, *options, error=None):
        environment = dict(os.environ, PATH=str(Path(sys.executable).parent)
                           + os.pathsep + os.environ.get('PATH', ''))
        result = subprocess.run(['cmake', '-S', '.', '-B', 'build', *options],
                                cwd=self.root, env=environment, text=True, stdout=subprocess.PIPE,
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
        python, ninja = self.configure('-DCMAKE_DISABLE_FIND_PACKAGE_Python3=OFF',
                                       f'-DNINJA_EXECUTABLE={system}')
        self.assertTrue(python.is_file())
        self.assertNotIn((self.root / 'build/private').resolve(), python.resolve().parents)
        self.assertEqual(ninja, system)
        self.configure('-DENABLE_NINJA=OFF', '-DNINJA_EXECUTABLE=missing',
                       error='Ninja is required')

    def test_mingw_supports_private_python_without_replacing_user_paths(self):
        python, _ = self.configure('-DTEST_MINGW=ON', '-DENABLE_ALL=ON',
                                   f'-DPython3_EXECUTABLE={sys.executable}')
        self.assertEqual(python, self.root / 'build/private/python/python.exe')
        python, _ = self.configure('-DENABLE_ALL=OFF')
        self.assertEqual(python, Path(sys.executable))
        python, _ = self.configure('-DCMAKE_DISABLE_FIND_PACKAGE_Python3=ON')
        self.assertEqual(python, self.root / 'build/private/python/python.exe')
        self.configure('-DENABLE_PYTHON=OFF', error='Python 3.8 or newer is required')
        python, _ = self.configure('-DENABLE_PYTHON=ON')
        self.assertEqual(python, self.root / 'build/private/python/python.exe')

    def test_brlcad_selects_python_without_optional_stacks(self):
        top_level = (SOURCE / 'CMakeLists.txt').read_text()
        selection = top_level.split('include(CMake/BextBuildTools.cmake)', 1)[1]
        selection = selection.split('# zlib-ng compatibility', 1)[0]
        python_wrapper = self.root / 'python'
        python_wrapper.mkdir()
        shutil.copy2(SOURCE / 'python/BextPackage.cmake', python_wrapper)
        (python_wrapper / 'CMakeLists.txt').write_text(
            'file(WRITE "${CMAKE_BINARY_DIR}/python-added" "${ENABLE_PYTHON}")\n')
        declaration = next(line for line in top_level.splitlines()
                           if line.startswith('add_project(python'))
        fixture = self.root / 'CMakeLists.txt'
        fixture.write_text(fixture.read_text().replace(
            'bext_select_build_tool(PYTHON)',
            f'include("{SOURCE.as_posix()}/CMake/BextDependencyInventory.cmake")\n'
            'set(USE_BRLCAD ON)\n' + selection + declaration))
        system = Path(sys.executable)
        python, _ = self.configure(f'-DPython3_EXECUTABLE={system}',
                                   f'-DNINJA_EXECUTABLE={system}')
        self.assertEqual(python, system)
        self.assertEqual((self.root / 'build/python-added').read_text(), 'OFF')
        python, _ = self.configure('-DCMAKE_DISABLE_FIND_PACKAGE_Python3=ON')
        self.assertEqual(python, self.root / 'build/private/python/bin/python3')
        self.assertEqual((self.root / 'build/python-added').read_text(), 'ON')
        python, _ = self.configure('-DENABLE_ALL=ON',
                                   '-DCMAKE_DISABLE_FIND_PACKAGE_Python3=OFF')
        self.assertEqual(python, self.root / 'build/private/python/bin/python3')
        python, _ = self.configure('-DENABLE_PYTHON=OFF')
        self.assertEqual(python, system)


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
