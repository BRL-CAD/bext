// SPDX-License-Identifier: MIT
#include "engine.h"

#include <windows.h>
#include <algorithm>
#include <cctype>
#include <cstdlib>
#include <exception>
#include <iostream>
#include <regex>
#include <sstream>
#include <utility>

namespace native_make {
namespace {
std::vector<std::string> lines(const std::string& contents) {
    std::vector<std::string> result;
    std::istringstream input(contents);
    for (std::string line; std::getline(input, line);) {
        if (!line.empty() && line.back() == '\r') line.pop_back();
        result.push_back(line);
    }
    // NMake accepts an empty final fragment after a backslash-newline.
    if (!contents.empty() && contents.back() == '\n') result.emplace_back();
    return result;
}

std::string without_comment(const std::string& text) {
    std::string result;
    for (std::size_t index = 0; index < text.size(); ++index) {
        if (text[index] == '^' && index + 1 < text.size() && text[index + 1] == '#') { result += '#'; ++index; }
        else if (text[index] == '#') break;
        else result += text[index];
    }
    return result;
}

std::size_t target_colon(const std::string& text) {
    bool quoted = false;
    for (std::size_t index = 0; index < text.size(); ++index) {
        if (text[index] == '"') quoted = !quoted;
        if (text[index] != ':' || quoted) continue;
        // A drive prefix belongs to a filename, not to the rule separator.
        if (index + 1 < text.size() && (text[index + 1] == '\\' || text[index + 1] == '/')) continue;
        return index;
    }
    return std::string::npos;
}

std::vector<std::string> filenames(const std::string& text) {
    std::vector<std::string> result;
    for (const auto& name : words(text)) {
        if (name.find_first_of("*?") == std::string::npos) { result.push_back(name); continue; }
        WIN32_FIND_DATAW data{};
        const auto pattern = fs::u8path(name);
        const auto search = FindFirstFileW(pattern.c_str(), &data);
        if (search == INVALID_HANDLE_VALUE) {
            if (GetLastError() != ERROR_FILE_NOT_FOUND && GetLastError() != ERROR_PATH_NOT_FOUND) {
                throw std::system_error(static_cast<int>(GetLastError()), std::system_category(), "Expand " + name);
            }
            result.push_back(name);
            continue;
        }
        do {
            const auto found = fs::path(data.cFileName);
            if (found != L"." && found != L"..") result.push_back((pattern.parent_path() / found).u8string());
        } while (FindNextFileW(search, &data));
        const auto status = GetLastError();
        FindClose(search);
        if (status != ERROR_NO_MORE_FILES) throw std::system_error(static_cast<int>(status), std::system_category(), "Expand " + name);
    }
    return result;
}

std::optional<fs::file_time_type> modified(const std::string& name) {
    const auto path = fs::u8path(name);
    return fs::exists(path) ? std::optional<fs::file_time_type>(fs::last_write_time(path)) : std::nullopt;
}

class InlineCleanup {
public:
    ~InlineCleanup() {
        for (const auto& file : files) {
            std::error_code error;
            fs::remove(file, error);
            if (error) std::cerr << "bext-make: cannot remove inline file " << file.u8string() << ": " << error.message() << '\n';
        }
    }
    std::vector<fs::path> files;
};
}

Engine::Node& Engine::node(const std::string& name) {
    auto& result = nodes_[path_key(fs::u8path(name))];
    if (result.name.empty()) result.name = name;
    return result;
}

void Engine::parse(const fs::path& path) {
    const auto key = path_key(path);
    if (!includes_.insert(key).second) throw std::runtime_error("Recursive include: " + path.u8string());
    const auto input = lines(read_file(path));
    struct Conditional { bool parent; bool taken; bool active; bool had_else = false; };
    std::vector<Conditional> conditionals;
    const auto active = [&] { return conditionals.empty() || conditionals.back().active; };
    std::optional<std::string> continuation;
    const auto continuation_end = [](const std::string& line) {
        if (line.empty()) return std::string::npos;
        const auto end = line.size() - 1;
        if (line[end] != '\\' && line[end] != '^') return std::string::npos;
        std::size_t escapes = 0;
        for (auto position = end; position > 0 && line[position - 1] == '^'; --position) ++escapes;
        return escapes % 2 == 0 ? end : std::string::npos;
    };
    const auto fragment = [](const std::string& line) {
        const auto first = line.find_first_not_of(" \t");
        return first == std::string::npos ? std::string{} : line.substr(first);
    };
    std::size_t line_number = 0;
    try {
        for (std::size_t index = 0; index < input.size(); ++index) {
            line_number = index + 1;
            auto raw = input[index];
            auto text = trim(without_comment(raw));
            if (!text.empty() && text.front() == '!') {
                for (auto end = continuation_end(raw); end != std::string::npos; end = continuation_end(raw)) {
                    if (++index == input.size()) throw std::runtime_error("Unterminated directive continuation");
                    raw.erase(end);
                    raw += ' ' + fragment(input[index]);
                }
            } else if (active()) {
                if (text.empty() && !trim(raw).empty()) continue;
                if (continuation) raw = *continuation + fragment(raw);
                const auto end = continuation_end(raw);
                if (end != std::string::npos) {
                    continuation = raw.substr(0, end) + ' ';
                    continue;
                }
                continuation.reset();
            }
            text = trim(without_comment(raw));
            if (text.empty()) continue;
            if (text.front() == '!') {
                const auto separator = text.find_first_of(" \t");
                const auto directive = lower(text.substr(1, separator == std::string::npos ? separator : separator - 1));
                const auto argument = separator == std::string::npos ? std::string{} : trim(text.substr(separator + 1));
                if (directive == "if" || directive == "ifdef" || directive == "ifndef") {
                    const bool parent = active();
                    bool result = false;
                    if (parent) {
                        const auto expanded = macros_.expand(argument);
                        result = directive == "if" ? evaluate_expression(expanded, macros_) : macros_.contains(trim(expanded));
                        if (directive == "ifndef") result = !result;
                    }
                    conditionals.push_back({parent, result, parent && result});
                } else if (directive == "elseif" || directive == "else") {
                    if (conditionals.empty() || conditionals.back().had_else) throw std::runtime_error("Unmatched !" + directive);
                    auto& conditional = conditionals.back();
                    const bool eligible = conditional.parent && !conditional.taken;
                    conditional.active = eligible && (directive == "else" || evaluate_expression(macros_.expand(argument), macros_));
                    conditional.taken = conditional.taken || conditional.active;
                    conditional.had_else = directive == "else";
                } else if (directive == "endif") {
                    if (conditionals.empty()) throw std::runtime_error("Unmatched !endif");
                    conditionals.pop_back();
                } else if (!active()) {
                    continue;
                } else if (directive == "include") {
                    auto name = unquote(macros_.expand(argument));
                    if (name.size() >= 2 && name.front() == '<' && name.back() == '>') name = name.substr(1, name.size() - 2);
                    auto include = fs::u8path(name);
                    if (!fs::exists(include) && fs::exists(path.parent_path() / include)) include = path.parent_path() / include;
                    parse(include);
                } else if (directive == "undef") {
                    macros_.undefine(trim(macros_.expand(argument)));
                } else if (directive == "message") {
                    std::cout << macros_.expand(argument) << '\n';
                } else if (directive == "error") {
                    throw std::runtime_error(macros_.expand(argument));
                } else {
                    throw std::runtime_error("Unsupported directive: !" + directive);
                }
                continue;
            }
            const bool recipe = std::isspace(static_cast<unsigned char>(raw.front())) && !current_commands_.empty();
            static const std::regex assignment(R"(^\s*([A-Za-z0-9_.]+)\s*=(.*)$)");
            std::smatch definition;
            if (std::regex_match(raw, definition, assignment)) {
                if (active()) {
                    macros_.define(definition[1].str(), trim(without_comment(definition[2].str())));
                    current_commands_.clear();
                }
                continue;
            }
            if (recipe || raw.find("<<") != std::string::npos) {
                Command command{trim(raw), {}};
                std::size_t start = 0;
                while ((start = command.text.find("<<", start)) != std::string::npos) {
                    auto end = command.text.find_first_of(" \t", start + 2);
                    if (end == std::string::npos) end = command.text.size();
                    InlineFile file;
                    file.name = command.text.substr(start + 2, end - start - 2);
                    file.marker = '\x1f' + std::to_string(command.files.size()) + '\x1e';
                    command.text.replace(start, end - start, file.marker);
                    start += file.marker.size();
                    bool terminated = false;
                    while (++index < input.size()) {
                        const auto closing = trim(input[index]);
                        if (closing.rfind("<<", 0) == 0) {
                            const auto mode = upper(trim(closing.substr(2)));
                            if (!mode.empty() && mode != "KEEP" && mode != "NOKEEP") throw std::runtime_error("Unsupported inline-file terminator: " + closing);
                            file.keep = mode == "KEEP";
                            terminated = true;
                            break;
                        }
                        file.contents += input[index] + '\n';
                    }
                    if (!terminated) throw std::runtime_error("Unterminated inline file");
                    command.files.push_back(std::move(file));
                }
                if (active()) {
                    if (current_commands_.empty()) throw std::runtime_error("Recipe has no target");
                    for (auto commands : current_commands_) commands->push_back(command);
                }
            } else if (active()) {
                rule(macros_.expand(text));
            }
        }
        if (!conditionals.empty()) throw std::runtime_error("Unterminated conditional");
        if (continuation) throw std::runtime_error("Unterminated continuation");
    } catch (const std::exception& error) {
        includes_.erase(key);
        throw std::runtime_error(path.u8string() + ':' + std::to_string(line_number) + ": " + error.what());
    }
    includes_.erase(key);
}

void Engine::rule(const std::string& text) {
    const auto colon = target_colon(text);
    if (colon == std::string::npos) throw std::runtime_error("Expected an assignment or rule: " + text);
    const auto target_text = trim(text.substr(0, colon));
    auto remainder = trim(text.substr(colon + 1));
    const bool double_colon = !remainder.empty() && remainder.front() == ':';
    if (double_colon) remainder = trim(remainder.substr(1));
    const auto semicolon = remainder.find(';');
    const auto dependency_text = remainder.substr(0, semicolon);
    current_commands_.clear();
    if (target_text == ".SUFFIXES") return;
    if (target_text == ".PHONY") {
        for (const auto& name : filenames(dependency_text)) node(name).phony = true;
        return;
    }
    if (target_text == ".SILENT") { options_.silent = true; return; }
    if (target_text == ".IGNORE") { options_.ignore_errors = true; return; }
    static const std::regex directory_rule(R"(^\{(.*)\}(\.[^{}]+)\{(.*)\}(\.[^{}]+)$)");
    static const std::regex suffix_rule(R"(^(\.[^.]+)(\.[^.]+)$)");
    std::smatch match;
    if (std::regex_match(target_text, match, directory_rule)) {
        inference_.push_back({unquote(match[1].str()), match[2].str(), unquote(match[3].str()), match[4].str(), {}});
        current_commands_.push_back(&inference_.back().commands);
    } else if (std::regex_match(target_text, match, suffix_rule)) {
        inference_.push_back({{}, match[1].str(), {}, match[2].str(), {}});
        current_commands_.push_back(&inference_.back().commands);
    } else {
        if (double_colon) throw std::runtime_error("Explicit double-colon rules are not supported: " + target_text);
        for (const auto& name : filenames(target_text)) {
            auto& target = node(name);
            target.explicit_rule = true;
            const auto dependencies = words(dependency_text, true);
            target.dependencies.insert(target.dependencies.end(), dependencies.begin(), dependencies.end());
            current_commands_.push_back(&target.commands);
            if (default_target_.empty()) default_target_ = name;
        }
    }
    if (semicolon != std::string::npos) {
        const Command command{trim(remainder.substr(semicolon + 1)), {}};
        for (auto commands : current_commands_) commands->push_back(command);
    }
}

void Engine::infer(Node& target) {
    const auto path = fs::u8path(target.name);
    std::set<std::string> explicit_dependencies;
    for (const auto& dependency : target.dependencies) {
        if (dependency.find_first_of("$*?") == std::string::npos) explicit_dependencies.insert(path_key(fs::u8path(unquote(dependency))));
    }
    const auto choose = [&](bool explicit_only) {
        for (auto rule = inference_.rbegin(); rule != inference_.rend(); ++rule) {
            if (lower(path.extension().u8string()) != lower(rule->target_extension)) continue;
            const auto directory = rule->target_directory.empty() ? path.parent_path() : fs::u8path(rule->target_directory);
            if (path_key(directory) != path_key(path.parent_path())) continue;
            const auto source_directory = rule->source_directory.empty() ? path.parent_path() : fs::u8path(rule->source_directory);
            const auto source = source_directory / fs::u8path(path.stem().u8string() + rule->source_extension);
            const auto key = path_key(source);
            if (explicit_only && !explicit_dependencies.count(key)) continue;
            const auto generated = nodes_.find(key);
            if (!fs::exists(source) && (generated == nodes_.end() || !generated->second.explicit_rule)) continue;
            target.dependencies.erase(std::remove_if(target.dependencies.begin(), target.dependencies.end(), [&](const std::string& dependency) {
                return dependency.find_first_of("$*?") == std::string::npos && path_key(fs::u8path(unquote(dependency))) == key;
            }), target.dependencies.end());
            target.dependencies.insert(target.dependencies.begin(), '"' + source.u8string() + '"');
            if (target.commands.empty()) target.commands = rule->commands;
            return true;
        }
        return false;
    };
    // A declared generated source takes precedence over a different existing
    // source with the same basename (notably Itk's version resources).
    if (!choose(true)) choose(false);
}

void Engine::execute(const Command& command, const AutomaticVariables& automatic) {
    const auto expanded = macros_.expand(command.text, automatic);
    std::string text;
    for (std::size_t index = 0; index < expanded.size(); ++index) {
        if (expanded[index] == '%' && index + 1 < expanded.size()) {
            if (expanded[index + 1] == '%') { text += '%'; ++index; continue; }
            if (expanded[index + 1] == 's') { text += automatic.first_dependency; ++index; continue; }
            if (expanded[index + 1] == '|') throw std::runtime_error("Legacy filename-parts formats are not supported");
        }
        text += expanded[index];
    }
    bool silent = options_.silent;
    bool ignore = options_.ignore_errors;
    while (!text.empty() && (text.front() == '@' || text.front() == '-')) {
        if (text.front() == '@') silent = true;
        else ignore = true;
        text = trim(text.substr(1));
    }
    InlineCleanup cleanup;
    for (const auto& file : command.files) {
        const auto name = macros_.expand(file.name, automatic);
        const auto path = name.empty() ? (options_.dry_run ? fs::temp_directory_path() / L"bext-make-inline.tmp" : temporary_file()) : fs::u8path(unquote(name));
        if (!options_.dry_run) {
            if (!file.keep) cleanup.files.push_back(path);
            write_file(path, macros_.expand(file.contents, automatic));
        }
        const auto position = text.find(file.marker);
        if (position == std::string::npos) throw std::runtime_error("Inline-file marker was lost during expansion");
        text.replace(position, file.marker.size(), '"' + path.u8string() + '"');
    }
    if (text.empty()) return;
    if (!silent || options_.dry_run) std::cout << text << std::endl;
    if (options_.dry_run) return;
    const auto status = run_command(text);
    if (status && !ignore) throw CommandError("Command failed (" + std::to_string(status) + "): " + text, status);
}

Engine::Node& Engine::update(const std::string& name) {
    auto& target = node(name);
    if (target.state == Node::State::complete) return target;
    if (target.state == Node::State::visiting) throw std::runtime_error("Dependency cycle at " + name);
    if (target.state == Node::State::failed) throw std::runtime_error("Dependency previously failed: " + name);
    target.state = Node::State::visiting;
    try {
        if (target.commands.empty() || target.dependencies.empty()) infer(target);
        const auto before = modified(name);
        if (!target.explicit_rule && target.commands.empty() && !before) throw std::runtime_error("No rule to make " + name);
        AutomaticVariables automatic;
        automatic.target = target.name;
        bool outdated = options_.always_build || target.phony || !before;
        std::exception_ptr dependency_failure;
        for (const auto& dependency : target.dependencies) {
            for (const auto& expanded : filenames(macros_.expand(dependency, automatic))) {
                try {
                    auto& prerequisite = update(expanded);
                    automatic.dependencies.push_back(expanded);
                    if (automatic.first_dependency.empty()) automatic.first_dependency = expanded;
                    if (!before || !prerequisite.modified || *prerequisite.modified > *before) {
                        outdated = true;
                        automatic.newer_dependencies.push_back(expanded);
                    }
                } catch (...) {
                    if (!options_.keep_going) throw;
                    if (!dependency_failure) dependency_failure = std::current_exception();
                }
            }
        }
        if (dependency_failure) std::rethrow_exception(dependency_failure);
        if (outdated) for (const auto& command : target.commands) execute(command, automatic);
        target.modified = target.phony ? std::nullopt : modified(name);
        target.state = Node::State::complete;
        return target;
    } catch (...) {
        target.state = Node::State::failed;
        throw;
    }
}

int Engine::build(const std::vector<std::string>& targets) {
    const auto goals = targets.empty() ? std::vector<std::string>{default_target_} : targets;
    if (goals.empty() || goals.front().empty()) throw std::runtime_error("No default target");
    int status = EXIT_SUCCESS;
    for (const auto& goal : goals) {
        try { update(goal); }
        catch (const CommandError& error) {
            if (!options_.keep_going) throw;
            if (status == EXIT_SUCCESS) status = error.status;
            std::cerr << "bext-make: " << error.what() << '\n';
        } catch (const std::exception& error) {
            if (!options_.keep_going) throw;
            if (status == EXIT_SUCCESS) status = EXIT_FAILURE;
            std::cerr << "bext-make: " << error.what() << '\n';
        }
    }
    return status;
}
}
