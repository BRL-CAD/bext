// SPDX-License-Identifier: MIT
#include "engine.h"

#include <windows.h>
#include <cstdlib>
#include <iostream>
#include <sstream>

namespace {
using namespace native_make;
constexpr auto overrides_variable = L"BEXT_MAKE_OVERRIDES";

std::string inherited_overrides() {
    const auto size = GetEnvironmentVariableW(overrides_variable, nullptr, 0);
    if (!size) return {};
    std::wstring value(size, L'\0');
    if (!GetEnvironmentVariableW(overrides_variable, value.data(), size)) throw std::runtime_error("Cannot read inherited macro overrides");
    value.resize(size - 1);
    return utf8(value);
}

void override_macro(Macros& macros, std::map<std::string, std::string>& overrides, const std::string& argument) {
    const auto equals = argument.find('=');
    if (equals == std::string::npos || equals == 0 || argument.find_first_of("\r\n") != std::string::npos) throw std::runtime_error("Invalid command-line macro: " + argument);
    const auto name = argument.substr(0, equals);
    const auto value = argument.substr(equals + 1);
    macros.define(name, value, true);
    overrides[name] = value;
}
}

int wmain(int argc, wchar_t* argv[]) {
    try {
        Macros macros;
        macros.environment();
        macros.define("MAKE", '"' + executable_path().u8string() + '"');
        macros.define("MAKEDIR", fs::current_path().u8string());
        macros.define("MAKEFLAGS", "");
        std::map<std::string, std::string> overrides;
        std::istringstream inherited(inherited_overrides());
        for (std::string line; std::getline(inherited, line);) if (!line.empty()) override_macro(macros, overrides, line);
        Options options;
        bool predefined_macros = true;
        fs::path makefile = L"Makefile";
        std::vector<std::string> targets;
        for (int index = 1; index < argc; ++index) {
            const auto argument = utf8(argv[index]);
            if (argument == "--version") { std::cout << "bext-make " BEXT_MAKE_VERSION "\n"; return EXIT_SUCCESS; }
            if (argument == "--help" || argument == "/?") {
                std::cout << "Usage: bext-make [/f makefile] [/naskir] [NAME=value] [targets]\n"
                    "Serial Windows make with the NMake syntax used by bext's Tcl stack.\n";
                return EXIT_SUCCESS;
            }
            if (argument.find('=') != std::string::npos) { override_macro(macros, overrides, argument); continue; }
            if (argument == "-" || argument == "/") continue;
            if (!argument.empty() && (argument.front() == '/' || argument.front() == '-')) {
                auto flags = lower(argument.substr(1));
                if (flags == "nologo") continue;
                for (std::size_t position = 0; position < flags.size(); ++position) {
                    switch (flags[position]) {
                    case 'f':
                        if (position + 1 < flags.size()) { makefile = fs::u8path(argument.substr(position + 2)); position = flags.size(); }
                        else { if (++index == argc) throw std::runtime_error("Missing makefile after /f"); makefile = argv[index]; }
                        break;
                    case 'n': options.dry_run = true; break;
                    case 'a': options.always_build = true; break;
                    case 's': options.silent = true; break;
                    case 'i': options.ignore_errors = true; break;
                    case 'k': options.keep_going = true; break;
                    case 'r': predefined_macros = false; break;
                    default: throw std::runtime_error("Unsupported option: " + argument);
                    }
                }
            } else targets.push_back(argument);
        }
        if (predefined_macros) {
            if (!macros.contains("CC")) macros.define("CC", "cl");
            if (!macros.contains("RC")) macros.define("RC", "rc");
        }
        // Recursive invocations must retain command-line precedence over file macros.
        std::string serialized;
        for (const auto& entry : overrides) serialized += entry.first + '=' + entry.second + '\n';
        if (!SetEnvironmentVariableW(overrides_variable, wide(serialized).c_str())) throw std::runtime_error("Cannot export recursive macro overrides");
        std::string flags;
        if (options.dry_run) flags += 'N';
        if (options.always_build) flags += 'A';
        if (options.silent) flags += 'S';
        if (options.ignore_errors) flags += 'I';
        if (options.keep_going) flags += 'K';
        macros.define("MAKEFLAGS", flags);
        Engine engine(macros, options);
        engine.parse(makefile);
        return engine.build(targets);
    } catch (const CommandError& error) {
        std::cerr << "bext-make: " << error.what() << '\n';
        return error.status;
    } catch (const std::exception& error) {
        std::cerr << "bext-make: " << error.what() << '\n';
        return EXIT_FAILURE;
    }
}
