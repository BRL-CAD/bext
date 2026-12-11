if(NOT IS_DIRECTORY "${SourceDirectory}")
  message(FATAL_ERROR "SourceDirectory must name the staged Windows source tree")
endif()

set(compiler_command [=[lstrcpy(cmdline, "cl.exe -nologo -c -TC -Zs -X -Fp.\\_junk.pch ");]=])
set(linker_command [=[lstrcpy(cmdline, "link.exe -nologo ");]=])
set(selected_compiler [=[if (!BextSelectedToolCommand(cmdline, sizeof(cmdline), "BEXT_NMAKE_CC",
            " -nologo -TC -Zs -X ")) { return 2; }]=])
set(selected_linker [=[if (!BextSelectedToolCommand(cmdline, sizeof(cmdline), "BEXT_NMAKE_LINKER",
            " -nologo ")) { return 2; }]=])
set(compiler_result [=[return !(strstr(Out.buffer, "D4002")]=])
set(linker_result [=[return !(strstr(Out.buffer, "LNK1117")]=])
set(selected_compiler_result [=[return !(strstr(Out.buffer, "error:") != NULL
            || strstr(Err.buffer, "error:") != NULL
            || strstr(Out.buffer, "warning:") != NULL
            || strstr(Err.buffer, "warning:") != NULL
            || strstr(Out.buffer, "D4002")]=])
set(selected_linker_result [=[return !(strstr(Out.buffer, "unknown argument") != NULL
            || strstr(Err.buffer, "unknown argument") != NULL
            || strstr(Out.buffer, "LNK1117")]=])
set(tool_selection [=[#include <stdio.h>
#include <stdlib.h>

/* Probe the same tools selected for compilation and linking. */
static int BextSelectedToolCommand(char *command, size_t capacity,
        const char *variable, const char *arguments)
{
    const char *tool = getenv(variable);
    int length;
    if (tool == NULL || *tool == '\0') {
        fprintf(stderr, "%s must select the native build tool\n", variable);
        return 0;
    }
    length = snprintf(command, capacity, "%s%s", tool, arguments);
    if (length < 0 || (size_t)length >= capacity) {
        fprintf(stderr, "%s exceeds the probe command buffer\n", variable);
        return 0;
    }
    return 1;
}
]=])

# Extensions may compile their local helper before locating Tcl's helper.
file(GLOB_RECURSE helpers "${SourceDirectory}/nmakehlp.c")
if(NOT helpers)
  message(FATAL_ERROR "No nmakehlp.c was found in the staged source tree")
endif()
foreach(helper IN LISTS helpers)
  file(READ "${helper}" contents)
  if(contents MATCHES "static int BextSelectedToolCommand")
    continue()
  endif()
  foreach(anchor IN ITEMS compiler_command linker_command compiler_result linker_result)
    string(FIND "${contents}" "${${anchor}}" position)
    if(position EQUAL -1)
      message(FATAL_ERROR "The pinned probe implementation changed in ${helper}")
    endif()
  endforeach()
  string(REPLACE "${compiler_command}" "${selected_compiler}" contents "${contents}")
  string(REPLACE "${linker_command}" "${selected_linker}" contents "${contents}")
  # Intel and LLVM use diagnostic text rather than MSVC's numbered warnings.
  # A warning about an ignored optimization option must fail the feature probe.
  string(REPLACE "${compiler_result}" "${selected_compiler_result}"
    contents "${contents}")
  string(REPLACE "${linker_result}" "${selected_linker_result}"
    contents "${contents}")
  string(REPLACE "#include <stdio.h>" "${tool_selection}" contents "${contents}")
  file(WRITE "${helper}" "${contents}")
endforeach()

# LLD accepts ICF as an option; MSVC's comma-separated iteration count is not
# part of LLD's option grammar.
file(GLOB_RECURSE rules "${SourceDirectory}/rules.vc")
set(nmake_environment_cc32 BEXT_NMAKE_CC)
set(nmake_environment_link32 BEXT_NMAKE_LINKER)
set(nmake_environment_lib32 BEXT_NMAKE_LIBRARIAN)
set(nmake_arguments_cc32 " -fuse-ld=lld")
foreach(rule IN LISTS rules)
  file(READ "${rule}" contents)
  string(REPLACE "-opt:icf,3" "-opt:icf" contents "${contents}")
  # NMake exports command-line macros to recursive invocations as environment
  # values, which the child's file defaults can override. Preserve tool choices
  # explicitly so bundled extensions do not revert to Microsoft's tools.
  foreach(tool IN ITEMS cc32 link32 lib32)
    set(environment "${nmake_environment_${tool}}")
    string(FIND "${contents}" "!ifdef ${environment}" selected_position)
    if(selected_position EQUAL -1)
      string(REGEX MATCH "(^|\n)${tool}[ \t]*=[^\r\n]*" default "${contents}")
      if(default STREQUAL "")
        message(FATAL_ERROR "The pinned ${tool} default changed in ${rule}")
      endif()
      string(REPLACE "${default}"
        "\n!ifdef ${environment}\n${tool} = $(${environment})${nmake_arguments_${tool}}\n!else${default}\n!endif"
        contents "${contents}")
    endif()
  endforeach()
  file(WRITE "${rule}" "${contents}")
endforeach()
