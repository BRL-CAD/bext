// SPDX-License-Identifier: MIT
#pragma once
#include "macros.h"

namespace native_make {
bool evaluate_expression(const std::string& text, const Macros& macros);
}
