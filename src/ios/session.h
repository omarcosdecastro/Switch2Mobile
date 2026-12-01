// SPDX-FileCopyrightText: Copyright 2026 Eglantine contributors
// SPDX-License-Identifier: GPL-3.0-or-later

#pragma once

#import <Foundation/Foundation.h>

#include <condition_variable>
#include <mutex>
#include <optional>
#include "common/settings_input.h"

@class CAMetalLayer;

namespace IOS {

class Session {
public:
    NSString* Run(NSURL* game, CAMetalLayer* layer, void (^onStarted)(void));
    void Stop();
    void SetPaused(bool paused);
    void SetController(Settings::PlayerInput player);

private:
    std::mutex mutex;
    std::condition_variable wake;
    bool stopped{};
    bool paused{};
    std::optional<Settings::PlayerInput> pendingController;
};

} // namespace IOS
