// SPDX-License-Identifier: MIT
#include "expression.h"

#include <cctype>
#include <cstdint>
#include <limits>
#include <map>

namespace native_make {
namespace {
std::int64_t signed_integer(std::uint32_t number) {
    constexpr auto maximum = std::numeric_limits<std::int32_t>::max();
    constexpr auto modulus = static_cast<std::int64_t>(std::numeric_limits<std::uint32_t>::max()) + 1;
    return number <= maximum ? number : static_cast<std::int64_t>(number) - modulus;
}

struct Value {
    std::string text;
    bool quoted = false;
    std::int64_t number() const {
        if (text.empty()) return 0;
        std::size_t length = 0;
        const auto result = std::stoll(text, &length, 0);
        if (length != text.size()) throw std::runtime_error("Invalid integer in condition: " + text);
        return signed_integer(static_cast<std::uint32_t>(result));
    }
    bool truth() const { return quoted ? !text.empty() : number() != 0; }
};

Value integer(std::int64_t number) { return {std::to_string(signed_integer(static_cast<std::uint32_t>(number))), false}; }

class Expression {
public:
    Expression(const std::string& text, const Macros& macros) : text_(text), macros_(macros) { next(); }
    bool evaluate() {
        const auto result = binary(0);
        if (!token_.empty()) fail("Unexpected token " + token_);
        return result.truth();
    }
private:
    [[noreturn]] void fail(const std::string& message) const { throw std::runtime_error(message + " in condition: " + text_); }
    void next() {
        while (position_ < text_.size() && std::isspace(static_cast<unsigned char>(text_[position_]))) ++position_;
        token_.clear();
        quoted_ = false;
        if (position_ == text_.size()) return;
        const auto first = text_[position_++];
        if (first == '"') {
            quoted_ = true;
            while (position_ < text_.size() && text_[position_] != '"') token_ += text_[position_++];
            if (position_ == text_.size()) fail("Unterminated string");
            ++position_;
            return;
        }
        if (first == '[') {
            token_ = "[";
            bool in_quotes = false;
            for (; position_ < text_.size(); ++position_) {
                const auto c = text_[position_];
                if (c == '^' && position_ + 1 < text_.size()) {
                    token_ += c;
                    token_ += text_[++position_];
                } else if (c == '"') { in_quotes = !in_quotes; token_ += c; }
                else if (c == ']' && !in_quotes) { ++position_; return; }
                else token_ += c;
            }
            fail("Unterminated command");
        }
        token_ += first;
        const std::string punctuation = "()!~+-*/%<>=&|^";
        if (punctuation.find(first) != std::string::npos) {
            if (position_ < text_.size()) {
                const auto pair = token_ + text_[position_];
                if (precedence().count(pair)) { token_ = pair; ++position_; }
            }
            return;
        }
        while (position_ < text_.size() && !std::isspace(static_cast<unsigned char>(text_[position_])) &&
               punctuation.find(text_[position_]) == std::string::npos) token_ += text_[position_++];
    }

    void require(const std::string& expected) {
        if (quoted_ || token_ != expected) fail("Expected " + expected);
        next();
    }

    Value primary() {
        const auto token = token_;
        const auto quoted = quoted_;
        if (!quoted && token.empty()) fail("Expected a value");
        next();
        if (quoted) return {token, true};
        if (token == "(") { const auto result = binary(0); require(")"); return result; }
        if (token == "!" || token == "~" || token == "-" || token == "+") {
            const auto result = primary();
            if (token == "!") return integer(!result.truth());
            if (token == "~") return integer(~result.number());
            return integer(token == "-" ? -result.number() : result.number());
        }
        const auto function = lower(token);
        if (function == "defined" || function == "exist" || function == "exists") {
            if (quoted_ || token_ != "(") fail("Expected (");
            const auto start = position_;
            int depth = 1;
            bool in_quotes = false;
            for (; position_ < text_.size(); ++position_) {
                const auto c = text_[position_];
                if (c == '"') in_quotes = !in_quotes;
                else if (!in_quotes && c == '(') ++depth;
                else if (!in_quotes && c == ')' && --depth == 0) break;
            }
            if (position_ == text_.size()) fail("Unterminated function argument");
            const auto name = unquote(text_.substr(start, position_ - start));
            if (name.empty()) fail("Expected function argument");
            ++position_;
            next();
            return integer(function == "defined" ? macros_.contains(name) : fs::exists(fs::u8path(name)));
        }
        if (token.front() == '[') return integer(run_command(token.substr(1)));
        return {token, false};
    }

    static const std::map<std::string, int>& precedence() {
        static const std::map<std::string, int> levels = {
            {"||", 1}, {"&&", 2}, {"|", 3}, {"^", 4}, {"&", 5},
            {"==", 6}, {"!=", 6}, {"<", 7}, {"<=", 7}, {">", 7}, {">=", 7},
            {"<<", 8}, {">>", 8}, {"+", 9}, {"-", 9}, {"*", 10}, {"/", 10}, {"%", 10}
        };
        return levels;
    }

    Value binary(int minimum) {
        auto left = primary();
        for (;;) {
            const auto found = quoted_ ? precedence().end() : precedence().find(token_);
            if (found == precedence().end() || found->second < minimum) return left;
            const auto operation = found->first;
            const auto priority = found->second;
            next();
            // NMake executes embedded commands before applying logical operators.
            // Tcl relies on both commands in [generate] && [append] being run.
            const auto right = binary(priority + 1);
            if (operation == "&&" || operation == "||") {
                left = integer(operation == "&&" ? left.truth() && right.truth() : left.truth() || right.truth());
            } else if (operation == "==" || operation == "!=") {
                const bool equal = left.quoted || right.quoted ? left.text == right.text : left.number() == right.number();
                left = integer(operation == "==" ? equal : !equal);
            } else {
                const auto a = left.number();
                const auto b = right.number();
                if (operation == "<") left = integer(a < b);
                else if (operation == "<=") left = integer(a <= b);
                else if (operation == ">") left = integer(a > b);
                else if (operation == ">=") left = integer(a >= b);
                else if (operation == "&") left = integer(a & b);
                else if (operation == "|") left = integer(a | b);
                else if (operation == "^") left = integer(a ^ b);
                else if (operation == "+") left = integer(a + b);
                else if (operation == "-") left = integer(a - b);
                else if (operation == "*") left = integer(a * b);
                else if (operation == "/" || operation == "%") {
                    if (b == 0) fail("Division by zero");
                    left = integer(operation == "/" ? a / b : a % b);
                } else {
                    constexpr auto bits = std::numeric_limits<std::uint32_t>::digits;
                    if (b < 0 || b >= bits) fail("Invalid shift count");
                    left = integer(operation == "<<" ? static_cast<std::int64_t>(static_cast<std::uint32_t>(a) << b) : a >> b);
                }
            }
        }
    }
    const std::string& text_;
    const Macros& macros_;
    std::size_t position_ = 0;
    std::string token_;
    bool quoted_ = false;
};
}

bool evaluate_expression(const std::string& text, const Macros& macros) { return Expression(text, macros).evaluate(); }
}
