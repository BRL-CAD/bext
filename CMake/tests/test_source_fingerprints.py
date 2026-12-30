"""Check source-cache invalidation without building dependencies or creating commits."""

import hashlib
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2]


class SourceFingerprintTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix='bext-source-state-')
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.source = self.root / 'source'
        self.wrapper = self.source / 'wrapper'
        upstream = self.wrapper / 'upstream'
        upstream.mkdir(parents=True)
        (upstream / 'CMakeLists.txt').write_text('# Source presence marker\n')
        # rev-parse only reads existing metadata; the fixture never creates commits.
        git_dir = subprocess.check_output(
            ['git', 'rev-parse', '--absolute-git-dir'], cwd=SOURCE, text=True).strip()
        (upstream / '.git').write_text('gitdir: ' + Path(git_dir).as_posix() + '\n')
        self.patch = self.wrapper / 'source.patch'
        self.settings = self.wrapper / 'settings.cmake'
        self.header = self.wrapper / 'settings.h'
        self.template = self.wrapper / 'settings.cmake.in'
        self.binary = self.wrapper / 'image.bin'
        self.patch.write_bytes(b'--- a/input\n+++ b/input\n@@ -1 +1 @@\n-old\n+new\n')
        self.settings.write_bytes(b'set(SETTING original)\n')
        self.header.write_bytes(b'#define SETTING original\n')
        self.template.write_bytes(b'set(SETTING @SETTING@)\n')
        self.text_inputs = (self.patch, self.settings, self.header, self.template)
        self.binary.write_bytes(b'\x00header\nbody\x00')
        self.build = self.root / 'build'
        self.stamp = self.build / 'wrapper/build_sha1_upstream.txt'
        self.marker = self.build / 'wrapper/compiled-work'
        self.reset_pending = self.build / 'wrapper.upstream.reset-pending'
        (self.source / 'CMakeLists.txt').write_text(
            'cmake_minimum_required(VERSION 3.26)\n'
            'project(source_state NONE)\n'
            'include("' + (SOURCE / 'CMake/Utils.cmake').as_posix() + '")\n'
            'add_subdirectory(wrapper)\n')
        (self.wrapper / 'CMakeLists.txt').write_text(
            'if(TEST_RESET_COMMAND)\n'
            '  set(CMAKE_COMMAND ${TEST_RESET_COMMAND})\n'
            'endif()\n'
            'git_submodule_init(upstream CMakeLists.txt\n'
            '  PATCH_FILES source.patch\n'
            '  INPUT_FILES settings.cmake settings.h settings.cmake.in image.bin)\n')
        self.configure()

    def configure(self, *options, success=True):
        result = subprocess.run(
            ['cmake', '-S', str(self.source), '-B', str(self.build), *options],
            text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        if success:
            self.assertEqual(result.returncode, 0, result.stdout)
        else:
            self.assertNotEqual(result.returncode, 0, result.stdout)
        return result.stdout

    def retain_work(self):
        self.marker.write_text('compiled work to preserve\n')

    def assert_text_hashes_canonical(self):
        stamp = self.stamp.read_text()
        for path in self.text_inputs:
            canonical = path.read_bytes().replace(b'\r\n', b'\n')
            self.assertIn(path.as_posix() + ':' + hashlib.sha256(canonical).hexdigest(),
                          stamp)

    def test_text_line_endings_preserve_work(self):
        self.retain_work()
        for windows in (True, False):
            with self.subTest(windows=windows):
                for path in self.text_inputs:
                    text = path.read_bytes().replace(b'\r\n', b'\n')
                    path.write_bytes(text.replace(b'\n', b'\r\n') if windows else text)
                self.assertNotIn('resetting build directory', self.configure())
                self.assertTrue(self.marker.is_file())
                self.assert_text_hashes_canonical()

    def test_text_hash_helper_preserves_signature_inputs(self):
        text_input = self.root / 'configure.cmake.in'
        result_file = self.root / 'hash.txt'
        script = self.root / 'hash.cmake'
        script.write_text(
            'include("' + (SOURCE / 'CMake/Utils.cmake').as_posix() + '")\n'
            'bext_text_file_hash(hash "' + text_input.as_posix() + '")\n'
            'file(WRITE "' + result_file.as_posix() + '" "${hash}")\n')
        text = b'set(OPTION enabled)\nset(OTHER disabled)\n'
        expected = hashlib.sha256(text).hexdigest()
        for contents in (text, text.replace(b'\n', b'\r\n')):
            with self.subTest(contents=contents):
                text_input.write_bytes(contents)
                result = subprocess.run(['cmake', '-P', str(script)], text=True,
                                        stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
                self.assertEqual(result.returncode, 0, result.stdout)
                self.assertEqual(result_file.read_text(), expected)

    def test_legacy_raw_crlf_hashes_migrate_without_reset(self):
        for windows in (True, False):
            with self.subTest(windows=windows):
                self.retain_work()
                stamp = self.stamp.read_text()
                for path in self.text_inputs:
                    text = path.read_bytes().replace(b'\r\n', b'\n')
                    crlf = text.replace(b'\n', b'\r\n')
                    stamp = stamp.replace(hashlib.sha256(text).hexdigest(),
                                          hashlib.sha256(crlf).hexdigest())
                    path.write_bytes(crlf if windows else text)
                self.stamp.write_text(stamp)
                self.assertNotIn('resetting build directory', self.configure())
                self.assertTrue(self.marker.is_file())
                self.assert_text_hashes_canonical()

    def test_text_content_changes_reset_work(self):
        for path in self.text_inputs:
            with self.subTest(path=path.name):
                self.retain_work()
                path.write_bytes(path.read_bytes() + b'# changed content\n')
                self.assertIn('resetting build directory', self.configure())
                self.assertFalse(self.marker.exists())

    def test_binary_line_ending_changes_reset_work(self):
        self.retain_work()
        self.binary.write_bytes(self.binary.read_bytes().replace(b'\n', b'\r\n'))
        self.assertIn('resetting build directory', self.configure())
        self.assertFalse(self.marker.exists())

    def test_source_revision_changes_reset_work(self):
        self.retain_work()
        lines = self.stamp.read_text().splitlines()
        lines[0] = '0' * 40
        self.stamp.write_text('\n'.join(lines))
        self.assertIn('resetting build directory', self.configure())
        self.assertFalse(self.marker.exists())

    def test_interrupted_reset_is_retried_with_matching_hashes(self):
        self.retain_work()
        self.reset_pending.write_text('interrupted cleanup\n')
        self.assertIn('resetting build directory', self.configure())
        self.assertFalse(self.marker.exists())
        self.assertFalse(self.reset_pending.exists())
        self.assert_text_hashes_canonical()

    def test_failed_reset_preserves_old_stamp_and_retry_marker(self):
        self.retain_work()
        old_stamp = self.stamp.read_text()
        self.patch.write_bytes(self.patch.read_bytes() + b'# changed content\n')
        failed_reset = self.root / 'failed_reset.py'
        failed_reset.write_text('import sys\nsys.exit("requested reset failure")\n')
        command = Path(sys.executable).as_posix() + ';' + failed_reset.as_posix()
        output = self.configure('-DTEST_RESET_COMMAND=' + command, success=False)
        self.assertIn('Cannot reset', output)
        self.assertIn('requested reset failure', ' '.join(output.split()))
        self.assertTrue(self.marker.exists())
        self.assertTrue(self.reset_pending.exists())
        self.assertEqual(self.stamp.read_text(), old_stamp)
        self.configure('-UTEST_RESET_COMMAND')
        self.assertFalse(self.marker.exists())
        self.assertFalse(self.reset_pending.exists())
        self.assert_text_hashes_canonical()


if __name__ == '__main__':
    unittest.main()
