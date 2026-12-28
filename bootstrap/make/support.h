// SPDX-License-Identifier: MIT
#pragma once

#include <filesystem>
#include <stdexcept>
#include <string>
#include <vector>

namespace native_make {
namespace fs = std::filesystem;

std::string trim(const std::string& text);
std::string lower(std::string text);
std::string upper(std::string text);
std::string unquote(const std::string& text);
std::vector<std::string> words(const std::string& text, bool preserve_quotes = false);
std::wstring wide(const std::string& text);
std::string utf8(const std::wstring& text);
std::string path_key(const fs::path& path);
std::string read_file(const fs::path& path);
void write_file(const fs::path& path, const std::string& contents);
int run_command(const std::string& command);
fs::path executable_path();
fs::path temporary_file();

class CommandError : public std::runtime_error {
public:
    CommandError(const std::string& message, int status)
        : std::runtime_error(message), status(status) {}
    int status;
};
}
