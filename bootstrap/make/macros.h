// SPDX-License-Identifier: MIT
#pragma once

#include "support.h"
#include <map>
#include <set>

namespace native_make {
struct AutomaticVariables {
    std::string target;
    std::string first_dependency;
    std::vector<std::string> dependencies;
    std::vector<std::string> newer_dependencies;
};

class Macros {
public:
    void environment();
    void define(const std::string& name, const std::string& value, bool command_line = false);
    void undefine(const std::string& name);
    bool contains(const std::string& name) const;
    std::string expand(const std::string& text, const AutomaticVariables& automatic = {}) const;
private:
    std::string expand(const std::string& text, const AutomaticVariables& automatic, std::set<std::string>& active) const;
    std::string value(const std::string& name, const AutomaticVariables& automatic, std::set<std::string>& active) const;
    struct Definition { std::string text; bool command_line; };
    std::map<std::string, Definition> definitions_;
    std::size_t generation_ = 0;
};
}
