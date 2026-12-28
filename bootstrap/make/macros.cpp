// SPDX-License-Identifier: MIT
#include "macros.h"

#include <windows.h>
#include <sstream>

namespace native_make {
namespace {
std::string join(const std::vector<std::string>& names) {
    std::string result;
    for (const auto& name : names) {
        if (!result.empty()) result += ' ';
        result += name.find_first_of(" \t") == std::string::npos ? name : '"' + name + '"';
    }
    return result;
}
}

void Macros::environment() {
    const auto block = GetEnvironmentStringsW();
    if (!block) throw std::runtime_error("Cannot read environment");
    try {
        for (auto entry = block; *entry; entry += wcslen(entry) + 1) {
            const auto text = utf8(entry);
            const auto separator = text.find('=');
            if (separator != std::string::npos && separator != 0) define(upper(text.substr(0, separator)), text.substr(separator + 1));
        }
    } catch (...) {
        FreeEnvironmentStringsW(block);
        throw;
    }
    FreeEnvironmentStringsW(block);
}

void Macros::define(const std::string& name, const std::string& value, bool command_line) {
    if (name.empty()) throw std::runtime_error("Empty macro name");
    const auto previous = definitions_.find(name);
    if (previous != definitions_.end() && previous->second.command_line && !command_line) return;
    auto text = value;
    // Snapshot this binding without eagerly resolving other macros. Tcl defines
    // project libraries after appending to its common linker macros.
    const auto reference = "$(" + name;
    std::size_t position = 0;
    std::string snapshot;
    while ((position = text.find(reference, position)) != std::string::npos) {
        const auto suffix = position + reference.size();
        if (suffix == text.size() || (text[suffix] != ')' && text[suffix] != ':')) {
            position = suffix;
            continue;
        }
        if (snapshot.empty()) {
            snapshot = '\x1f' + std::to_string(generation_++);
            definitions_[snapshot] = {previous == definitions_.end() ? std::string{} : previous->second.text, false};
        }
        text.replace(position + 2, name.size(), snapshot);
        position += snapshot.size() + 2;
    }
    definitions_[name] = {text, command_line};
}

void Macros::undefine(const std::string& name) {
    const auto found = definitions_.find(name);
    if (found != definitions_.end() && !found->second.command_line) definitions_.erase(found);
}

bool Macros::contains(const std::string& name) const { return definitions_.find(name) != definitions_.end(); }

std::string Macros::expand(const std::string& text, const AutomaticVariables& automatic) const {
    std::set<std::string> active;
    return expand(text, automatic, active);
}

std::string Macros::value(const std::string& name, const AutomaticVariables& automatic, std::set<std::string>& active) const {
    auto base = name;
    char modifier = '\0';
    if (base.size() > 1 && std::string("DFBR").find(base.back()) != std::string::npos &&
        std::string("@*?<").find(base.front()) != std::string::npos) {
        modifier = base.back();
        base.pop_back();
    }
    std::vector<std::string> names;
    if (base == "@") names = {automatic.target};
    else if (base == "<") names = {automatic.first_dependency};
    else if (base == "*") { auto path = fs::u8path(automatic.target); path.replace_extension(); names = {path.u8string()}; }
    else if (base == "**") names = automatic.dependencies;
    else if (base == "?") names = automatic.newer_dependencies;
    else {
        const auto found = definitions_.find(name);
        if (found == definitions_.end()) return {};
        if (!active.insert(name).second) throw std::runtime_error("Recursive macro: " + name);
        const auto result = expand(found->second.text, automatic, active);
        active.erase(name);
        return result;
    }
    if (modifier) {
        for (auto& item : names) {
            const auto path = fs::u8path(item);
            if (modifier == 'D') item = path.has_parent_path() ? path.parent_path().u8string() : ".";
            else if (modifier == 'F') item = path.filename().u8string();
            else if (modifier == 'B') item = path.stem().u8string();
            else { auto root = path; root.replace_extension(); item = root.u8string(); }
        }
    }
    return names.size() == 1 ? names.front() : join(names);
}

std::string Macros::expand(const std::string& text, const AutomaticVariables& automatic, std::set<std::string>& active) const {
    std::string result;
    for (std::size_t index = 0; index < text.size(); ++index) {
        if (text[index] != '$' || index + 1 == text.size()) { result += text[index]; continue; }
        const auto next = text[++index];
        if (next == '$') { result += '$'; continue; }
        std::string name(1, next);
        if (next == '(' || next == '{') {
            const char closing = next == '(' ? ')' : '}';
            const auto start = index + 1;
            int depth = 1;
            for (++index; index < text.size(); ++index) {
                if (text[index] == next) ++depth;
                else if (text[index] == closing && --depth == 0) break;
            }
            if (index == text.size()) throw std::runtime_error("Unterminated macro: " + text);
            name = expand(text.substr(start, index - start), automatic, active);
        } else if (next == '*' && index + 1 < text.size() && text[index + 1] == '*') {
            name += text[++index];
        }
        const auto separator = name.find(':');
        if (separator == std::string::npos) { result += value(name, automatic, active); continue; }
        auto replacement = value(name.substr(0, separator), automatic, active);
        const auto equals = name.find('=', separator + 1);
        if (equals == std::string::npos) throw std::runtime_error("Invalid macro substitution: " + name);
        const auto from = name.substr(separator + 1, equals - separator - 1);
        const auto to = name.substr(equals + 1);
        if (from.empty()) throw std::runtime_error("Empty macro substitution: " + name);
        std::size_t position = 0;
        while ((position = replacement.find(from, position)) != std::string::npos) {
            replacement.replace(position, from.size(), to);
            position += to.size();
        }
        result += replacement;
    }
    return result;
}
}
