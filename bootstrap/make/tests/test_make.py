"""Behavioral tests for the scoped native make tool."""

import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


TOOL = Path(sys.argv.pop(1)).resolve()


class MakeTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory(prefix='make-')
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)

    def write(self, name, contents):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(contents, encoding='utf-8')
        return path

    def run_make(self, *arguments, status=0):
        environment = dict(os.environ)
        environment.pop('BEXT_MAKE_OVERRIDES', None)
        environment.pop('RC', None)
        result = subprocess.run([TOOL, '/f', 'makefile', *arguments], cwd=self.root,
                                env=environment, text=True, capture_output=True)
        self.assertEqual(result.returncode, status, result.stdout + result.stderr)
        return result

    def test_macros_includes_and_command_line_precedence(self):
        self.write('settings', 'NAME=file\nWORDS=first\nWORDS=$(WORDS) second\n')
        self.write('makefile', '!include settings\nall:\n\t@echo $(NAME):$(WORDS:second=last)>result\n')
        self.run_make('NAME=command')
        self.assertEqual((self.root / 'result').read_text().strip(), 'command:first last')

    def test_generated_include_can_end_with_an_empty_continued_value(self):
        self.write('settings', 'VALUE=\\\n')
        self.write('makefile', '!include settings\nall:\n\t@echo [$(VALUE)]>result\n')
        self.run_make()
        self.assertEqual((self.root / 'result').read_text().strip(), '[]')

    def test_conditions_execute_embedded_commands_before_logical_operations(self):
        self.write('makefile', '''!if 0 && [echo executed>probe]
!error condition failed
!elseif (2 + 3 * 4 == 14) && !defined(MISSING)
!if [echo VALUE=generated>generated]
!error generation failed
!endif
!include generated
!else
!error condition failed
!endif
all:
\t@echo $(VALUE)>result
''')
        self.run_make()
        self.assertEqual((self.root / 'probe').read_text().strip(), 'executed')
        self.assertEqual((self.root / 'result').read_text().strip(), 'generated')

    def test_inline_files_and_automatic_variables(self):
        self.write('input', 'source')
        self.write('makefile', '''output: input
\t@type <<response.txt >$@
$(@F) $< $**
<<KEEP
''')
        self.run_make()
        self.assertEqual((self.root / 'output').read_text().strip(), 'output input input')
        self.assertTrue((self.root / 'response.txt').is_file())

    def test_inference_incremental_build_and_newer_prerequisites(self):
        source = self.write('source/unit.c', 'first')
        (self.root / 'objects').mkdir()
        self.write('makefile', '''all: objects\\unit.obj
{source}.c{objects}.obj::
\t@copy /y "$<" "$@" >nul
\t@echo built>>builds
''')
        self.run_make()
        self.run_make()
        self.assertEqual((self.root / 'builds').read_text().splitlines(), ['built'])
        stamp = (self.root / 'objects/unit.obj').stat().st_mtime_ns
        source.write_text('changed')
        os.utime(source, ns=(stamp + 2_000_000_000, stamp + 2_000_000_000))
        self.run_make()
        self.assertEqual((self.root / 'objects/unit.obj').read_text(), 'changed')

    def test_recursive_invocation_preserves_overrides(self):
        self.write('child', 'NAME=child\nall:\n\t@echo $(NAME)>result\n')
        self.write('makefile', 'NAME=parent\nall:\n\t@$(MAKE) -$(MAKEFLAGS) /f child\n')
        self.run_make('NAME=command')
        self.assertEqual((self.root / 'result').read_text().strip(), 'command')

    def test_failure_and_inline_cleanup(self):
        self.write('makefile', 'all:\n\t@type <<response.txt >nul & exit /b 7\ndata\n<<\n\t@echo wrong>unexpected\n')
        self.run_make(status=7)
        self.assertFalse((self.root / 'response.txt').exists())
        self.assertFalse((self.root / 'unexpected').exists())

    def test_dry_run_and_unsupported_syntax(self):
        self.write('makefile', 'all:\n\t@echo changed>result\n')
        self.run_make('/n')
        self.assertFalse((self.root / 'result').exists())
        self.write('makefile', '!unsupported operation\nall:\n')
        result = self.run_make(status=1)
        self.assertIn('makefile:1: Unsupported directive', result.stderr)

    def test_dependency_cycles_fail(self):
        self.write('makefile', 'first: second\nsecond: first\n')
        self.assertIn('Dependency cycle', self.run_make(status=1).stderr)

    def test_conditions_use_signed_32_bit_arithmetic(self):
        self.write('makefile', '''!if (0x7fffffff + 1 != -2147483648) || (0xffffffff != -1)
!error integer semantics differ
!endif
all:
\t@echo passed>result
''')
        self.run_make()

    def test_self_substitution_snapshots_the_previous_value(self):
        self.write('makefile', 'VALUE=8.6.18\nVALUE=$(VALUE:.= )\nall:\n\t@echo $(VALUE)>result\n')
        self.run_make()
        self.assertEqual((self.root / 'result').read_text().strip(), '8 6 18')

    def test_self_assignment_keeps_other_macro_references_deferred(self):
        self.write('makefile', 'VALUE=$(LATER)\nVALUE=$(VALUE) tail\nLATER=first\nall:\n\t@echo $(VALUE)>result\n')
        self.run_make()
        self.assertEqual((self.root / 'result').read_text().strip(), 'first tail')
        self.write('makefile', 'VALUE=$(LATER)\nVALUE=$(VALUE:.= )\nLATER=8.6.18\nall:\n\t@echo $(VALUE)>result\n')
        self.run_make()
        self.assertEqual((self.root / 'result').read_text().strip(), '8 6 18')

    def test_directives_select_fragments_of_continued_macros(self):
        self.write('makefile', 'VALUE=first \\\n!if 0\n wrong \\\n!else\n second \\\n!endif\n last\nall:\n\t@echo $(VALUE)>result\n')
        self.run_make()
        self.assertEqual((self.root / 'result').read_text().strip().split(), ['first', 'second', 'last'])

    def test_file_existence_accepts_path_characters_and_quotes(self):
        self.write('with-hyphen/input', '')
        self.write('with space/input', '')
        self.write('makefile', '!if !exist(with-hyphen/input) || !exist("with space/input")\n!error missing input\n!endif\nall:\n\t@echo passed>result\n')
        self.run_make()

    def test_escaped_final_backslash_does_not_continue_a_macro(self):
        self.write('makefile', 'FIRST=part^\\\nSECOND=value\nall:\n\t@echo $(FIRST) $(SECOND)>result\n')
        self.run_make()
        self.assertEqual((self.root / 'result').read_text().strip(), 'part\\ value')

    def test_space_after_backslash_prevents_continuation(self):
        self.write('makefile', 'FIRST=part\\ \nSECOND=value\nall:\n\t@echo $(FIRST) $(SECOND)>result\n')
        self.run_make()
        self.assertEqual((self.root / 'result').read_text().strip(), 'part\\ value')

    def test_suffix_inference_uses_the_current_directory(self):
        self.write('unit.c', 'source')
        self.write('makefile', 'all: unit.obj\n.c.obj:\n\t@copy /y "$<" "$@" >nul\n')
        self.run_make()
        self.assertEqual((self.root / 'unit.obj').read_text(), 'source')

    def test_explicit_recipe_can_use_an_inferred_source_with_legacy_percent_s(self):
        self.write('unit.c', 'source')
        self.write('makefile', 'unit.obj:\n\t@copy /y "%s" "$@" >nul\n.c.obj:\n\t@exit /b 99\n')
        self.run_make()
        self.assertEqual((self.root / 'unit.obj').read_text(), 'source')

    def test_inference_prefers_a_declared_generated_source(self):
        self.write('other/unit.rc', 'wrong')
        (self.root / 'generated').mkdir()
        self.write('makefile', '''unit.res: generated\\unit.rc
generated\\unit.rc:
\t@echo generated>$@
{generated}.rc{}.res:
\t@copy /y "$<" "$@" >nul
{other}.rc{}.res:
\t@copy /y "$<" "$@" >nul
''')
        self.run_make()
        self.assertEqual((self.root / 'unit.res').read_text().strip(), 'generated')

    def test_quoted_unicode_paths(self):
        self.write('source dir/λ.c', 'source')
        (self.root / 'object dir').mkdir()
        self.write('makefile', 'all: "object dir\\λ.obj"\n{source dir}.c{object dir}.obj::\n\t@copy /y "$<" "$@" >nul\n')
        self.run_make()
        self.assertEqual((self.root / 'object dir/λ.obj').read_text(), 'source')

    def test_keep_going_and_ignored_commands(self):
        self.write('makefile', 'bad:\n\t@exit /b 7\ngood:\n\t@-exit /b 9\n\t@echo passed>result\n')
        self.run_make('/k', 'bad', 'good', status=7)
        self.assertEqual((self.root / 'result').read_text().strip(), 'passed')

    def test_keep_going_builds_independent_prerequisites(self):
        self.write('makefile', 'all: bad good\n\t@echo wrong>unexpected\nbad:\n\t@exit /b 7\ngood:\n\t@echo passed>result\n')
        self.run_make('/k', status=7)
        self.assertEqual((self.root / 'result').read_text().strip(), 'passed')
        self.assertFalse((self.root / 'unexpected').exists())

    def test_resource_compiler_default_and_disabled_defaults(self):
        self.write('makefile', '!if !defined(RC)\n!error missing resource compiler\n!endif\nall:\n\t@echo passed>result\n')
        self.run_make()
        self.write('makefile', '!if defined(RC)\n!error unexpected default\n!endif\nall:\n\t@echo passed>result\n')
        self.run_make('/r')


if __name__ == '__main__':
    unittest.main()
