// SPDX-FileCopyrightText: Copyright 2026 Eglantine contributors
// SPDX-License-Identifier: GPL-3.0-or-later

#include "ios/controller.h"

#include <SDL3/SDL_joystick.h>

#include "common/param_package.h"
#include "common/scope_exit.h"
#include "input_common/main.h"

namespace IOS {

std::optional<Settings::PlayerInput> ControllerMapping::Update(InputCommon::InputSubsystem& inputs,
                                                              bool force) {
    // SDL's device watch updates the driver's enumeration during hotplug.
    SDL_LockJoysticks();
    SCOPE_EXIT { SDL_UnlockJoysticks(); };
    const auto devices = inputs.GetInputDevices();
    const Common::ParamPackage* active = nullptr;
    for (const auto& device : devices) {
        if (device.Get("engine", "") != "sdl" || device.Has("guid2")) {
            continue;
        }
        if (!active) {
            active = &device;
        }
        if (device.Serialize() == selected) {
            active = &device;
            break;
        }
    }

    const std::string next = active ? active->Serialize() : "";
    if (!force && next == selected) {
        return std::nullopt;
    }
    selected = next;
    Settings::PlayerInput player{};
    player.controller_type = Settings::ControllerType::ProController;
    player.connected = active != nullptr;
    if (active) {
        for (const auto& [index, binding] : inputs.GetButtonMappingForDevice(*active)) {
            player.buttons[index] = binding.Serialize();
        }
        for (const auto& [index, binding] : inputs.GetAnalogMappingForDevice(*active)) {
            player.analogs[index] = binding.Serialize();
        }
    }
    return player;
}

} // namespace IOS
