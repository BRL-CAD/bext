// SPDX-License-Identifier: MIT
#pragma once

#include "expression.h"
#include <deque>
#include <optional>

namespace native_make {
struct Options {
    bool dry_run = false;
    bool always_build = false;
    bool silent = false;
    bool ignore_errors = false;
    bool keep_going = false;
};

class Engine {
public:
    Engine(Macros& macros, Options options) : macros_(macros), options_(options) {}
    void parse(const fs::path& path);
    int build(const std::vector<std::string>& targets);
private:
    struct InlineFile {
        std::string marker;
        std::string name;
        std::string contents;
        bool keep = false;
    };
    struct Command { std::string text; std::vector<InlineFile> files; };
    struct Node {
        std::string name;
        std::vector<std::string> dependencies;
        std::vector<Command> commands;
        enum class State { initial, visiting, complete, failed };
        State state = State::initial;
        bool explicit_rule = false;
        bool phony = false;
        std::optional<fs::file_time_type> modified;
    };
    struct Inference {
        std::string source_directory;
        std::string source_extension;
        std::string target_directory;
        std::string target_extension;
        std::vector<Command> commands;
    };
    Node& node(const std::string& name);
    Node& update(const std::string& name);
    void infer(Node& target);
    void execute(const Command& command, const AutomaticVariables& automatic);
    void rule(const std::string& text);
    Macros& macros_;
    Options options_;
    std::map<std::string, Node> nodes_;
    std::deque<Inference> inference_;
    std::vector<std::vector<Command>*> current_commands_;
    std::set<std::string> includes_;
    std::string default_target_;
};
}
