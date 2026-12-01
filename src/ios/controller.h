// SPDX-FileCopyrightText: Copyright 2026 Eglantine contributors
// SPDX-License-Identifier: GPL-3.0-or-later

#pragma once

#include <optional>
#include <string>
#include "common/settings_input.h"

namespace InputCommon {
class InputSubsystem;
}

namespace IOS {

class ControllerMapping {
public:
    std::optional<Settings::PlayerInput> Update(InputCommon::InputSubsystem& inputs, bool force);

private:
    std::string selected;
};

} // namespace IOS
