// SPDX-License-Identifier: MIT
#include "support.h"

#include <windows.h>
#include <algorithm>
#include <cctype>
#include <cstdlib>
#include <fstream>
#include <iterator>
#include <limits>
#include <system_error>

namespace native_make {
namespace {
class Handle {
public:
    explicit Handle(HANDLE value) : value_(value) {}
    ~Handle() { if (value_ && value_ != INVALID_HANDLE_VALUE) CloseHandle(value_); }
    Handle(const Handle&) = delete;
    Handle& operator=(const Handle&) = delete;
private:
    HANDLE value_;
};

[[noreturn]] void windows_error(const std::string& operation) {
    throw std::system_error(static_cast<int>(GetLastError()), std::system_category(), operation);
}
}

std::string trim(const std::string& text) {
    const auto first = text.find_first_not_of(" \t\r\n");
    if (first == std::string::npos) return {};
    return text.substr(first, text.find_last_not_of(" \t\r\n") - first + 1);
}

std::string lower(std::string text) {
    std::transform(text.begin(), text.end(), text.begin(), [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
    return text;
}

std::string upper(std::string text) {
    std::transform(text.begin(), text.end(), text.begin(), [](unsigned char c) { return static_cast<char>(std::toupper(c)); });
    return text;
}

std::string unquote(const std::string& text) {
    auto result = trim(text);
    if (result.size() >= 2 && result.front() == '"' && result.back() == '"') return result.substr(1, result.size() - 2);
    return result;
}

std::vector<std::string> words(const std::string& text, bool preserve_quotes) {
    std::vector<std::string> result;
    std::string word;
    bool quoted = false;
    for (const char c : text) {
        if (c == '"') {
            quoted = !quoted;
            if (preserve_quotes) word += c;
        } else if (!quoted && std::isspace(static_cast<unsigned char>(c))) {
            if (!word.empty()) { result.push_back(word); word.clear(); }
        } else {
            word += c;
        }
    }
    if (quoted) throw std::runtime_error("Unterminated quoted name: " + text);
    if (!word.empty()) result.push_back(word);
    return result;
}

std::wstring wide(const std::string& text) {
    if (text.empty()) return {};
    const auto size = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, text.data(), static_cast<int>(text.size()), nullptr, 0);
    if (!size) windows_error("Decode UTF-8");
    std::wstring result(size, L'\0');
    if (!MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, text.data(), static_cast<int>(text.size()), result.data(), size)) windows_error("Decode UTF-8");
    return result;
}

std::string utf8(const std::wstring& text) {
    if (text.empty()) return {};
    const auto size = WideCharToMultiByte(CP_UTF8, WC_ERR_INVALID_CHARS, text.data(), static_cast<int>(text.size()), nullptr, 0, nullptr, nullptr);
    if (!size) windows_error("Encode UTF-8");
    std::string result(size, '\0');
    if (!WideCharToMultiByte(CP_UTF8, WC_ERR_INVALID_CHARS, text.data(), static_cast<int>(text.size()), result.data(), size, nullptr, nullptr)) windows_error("Encode UTF-8");
    return result;
}

std::string path_key(const fs::path& path) {
    return lower((path.empty() ? fs::current_path() : fs::absolute(path)).lexically_normal().generic_u8string());
}

std::string read_file(const fs::path& path) {
    std::ifstream stream(path, std::ios::binary);
    if (!stream) throw std::runtime_error("Cannot read " + path.u8string());
    std::string contents(std::istreambuf_iterator<char>(stream), {});
    if (stream.bad()) throw std::runtime_error("Read failed: " + path.u8string());
    const std::string utf8_bom = "\xef\xbb\xbf";
    if (contents.compare(0, utf8_bom.size(), utf8_bom) == 0) contents.erase(0, utf8_bom.size());
    return contents;
}

void write_file(const fs::path& path, const std::string& contents) {
    std::ofstream stream(path, std::ios::binary | std::ios::trunc);
    stream << contents;
    stream.close();
    if (!stream) throw std::runtime_error("Cannot write " + path.u8string());
}

int run_command(const std::string& command) {
    const auto length = GetEnvironmentVariableW(L"ComSpec", nullptr, 0);
    if (!length) windows_error("Find command interpreter");
    std::wstring interpreter(length, L'\0');
    if (!GetEnvironmentVariableW(L"ComSpec", interpreter.data(), length)) windows_error("Find command interpreter");
    interpreter.resize(length - 1);
    auto line = L"\"" + interpreter + L"\" /d /s /c \"" + wide(command) + L"\"";
    STARTUPINFOW startup{};
    startup.cb = sizeof(startup);
    PROCESS_INFORMATION process{};
    if (!CreateProcessW(interpreter.c_str(), line.data(), nullptr, nullptr, TRUE, 0, nullptr, nullptr, &startup, &process)) windows_error("Start command");
    Handle process_handle(process.hProcess);
    Handle thread_handle(process.hThread);
    if (WaitForSingleObject(process.hProcess, INFINITE) != WAIT_OBJECT_0) windows_error("Wait for command");
    DWORD status = EXIT_FAILURE;
    if (!GetExitCodeProcess(process.hProcess, &status)) windows_error("Read command status");
    return static_cast<int>(status);
}

fs::path executable_path() {
    std::wstring result(MAX_PATH, L'\0');
    for (;;) {
        const auto length = GetModuleFileNameW(nullptr, result.data(), static_cast<DWORD>(result.size()));
        if (!length) windows_error("Find executable");
        if (length < result.size()) { result.resize(length); return fs::path(result); }
        result.resize(result.size() * 2);
    }
}

fs::path temporary_file() {
    std::wstring name(MAX_PATH, L'\0');
    if (!GetTempFileNameW(fs::temp_directory_path().c_str(), L"bmk", 0, name.data())) windows_error("Create inline file");
    name.resize(name.find(L'\0'));
    return fs::path(name);
}
}
