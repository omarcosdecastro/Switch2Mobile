// SPDX-FileCopyrightText: Copyright 2026 Eglantine contributors
// SPDX-License-Identifier: GPL-3.0-or-later

#import <QuartzCore/CAMetalLayer.h>

#include <os/proc.h>
#include <sys/mman.h>
#include <unistd.h>

#include <exception>
#include <memory>
#include <utility>

#include "common/logging.h"
#include "common/settings.h"
#include "common/scope_exit.h"
#include "core/core.h"
#include "core/cpu_manager.h"
#include "core/file_sys/registered_cache.h"
#include "core/file_sys/vfs/vfs_real.h"
#include "core/frontend/emu_window.h"
#include "core/frontend/graphics_context.h"
#include "core/hle/service/am/applet_manager.h"
#include "core/hle/service/filesystem/filesystem.h"
#include "hid_core/hid_core.h"
#include "hid_core/frontend/emulated_controller.h"
#include "ios/session.h"
#include "video_core/gpu.h"

namespace IOS {
namespace {

bool CanAllocateJitMemory() {
    const long page_size = sysconf(_SC_PAGESIZE);
    if (page_size <= 0) {
        return false;
    }
    const auto bytes = static_cast<std::size_t>(page_size);
    void* const buffer = mmap(nullptr, bytes, PROT_READ | PROT_EXEC, MAP_PRIVATE | MAP_ANON, -1, 0);
    if (buffer == MAP_FAILED) {
        return false;
    }
    const bool allowed = mprotect(buffer, bytes, PROT_READ | PROT_WRITE) == 0 &&
                         mprotect(buffer, bytes, PROT_READ | PROT_EXEC) == 0;
    munmap(buffer, bytes);
    return allowed;
}

class Window final : public Core::Frontend::EmuWindow {
public:
    explicit Window([[maybe_unused]] CAMetalLayer* layer) {
#ifdef EGLANTINE_IOS_METAL
        window_info.type = Core::Frontend::WindowSystemType::Cocoa;
        window_info.render_surface = (__bridge void*)layer;
#else
        window_info.type = Core::Frontend::WindowSystemType::Headless;
#endif
        UpdateCurrentFramebufferLayout(1280, 720);
    }

    std::unique_ptr<Core::Frontend::GraphicsContext> CreateSharedContext() const override {
        return std::make_unique<Core::Frontend::GraphicsContext>();
    }

    bool IsShown() const override {
        return true;
    }
};

} // namespace

NSString* Session::Run(NSURL* game, CAMetalLayer* layer, void (^onStarted)(void)) {
    {
        std::scoped_lock lock{mutex};
        if (stopped) {
            return NSLocalizedString(@"Session ended.", nil);
        }
    }
    const size_t available = os_proc_available_memory();
    const auto previousScale = Settings::values.resolution_setup.GetValue();
    const bool reduceScale = available < (2ULL << 30) && previousScale == Settings::ResolutionSetup::Res1X;
    LOG_INFO(Frontend, "iOS launch headroom: {} MiB; reduce default render scale to 0.75x: {}",
             available >> 20, reduceScale);
    if (!CanAllocateJitMemory()) {
        LOG_WARNING(Frontend, "Dynarmic cannot allocate executable memory in this iOS process");
        return NSLocalizedString(@"This build requires a development environment that permits Dynarmic to allocate executable memory.", nil);
    }

    if (reduceScale) {
        Settings::values.resolution_setup.SetValue(Settings::ResolutionSetup::Res3_4X);
    }
    SCOPE_EXIT {
        if (reduceScale) {
            Settings::values.resolution_setup.SetValue(previousScale);
            Settings::UpdateRescalingInfo();
        }
    };
    Window window{layer};
    Core::System system;
    try {
        Settings::values.cpuopt_fastmem.SetValue(false);
        Settings::values.cpuopt_fastmem_exclusives.SetValue(false);
        Settings::values.use_disk_shader_cache.SetValue(false);
#ifdef EGLANTINE_IOS_METAL
        Settings::values.renderer_backend.SetValue(Settings::RendererBackend::Vulkan);
#else
        Settings::values.renderer_backend.SetValue(Settings::RendererBackend::Null);
#endif
        system.Initialize();
        system.ApplySettings();
        system.SetContentProvider(std::make_unique<FileSys::ContentProviderUnion>());
        system.SetFilesystem(std::make_shared<FileSys::RealVfsFilesystem>());
        system.GetFileSystemController().CreateFactories(*system.GetFilesystem());
        {
            std::scoped_lock lock{mutex};
            if (pendingController) {
                Settings::values.players.GetValue()[0] = std::move(*pendingController);
                pendingController.reset();
            }
        }
        system.HIDCore().ReloadInputDevices();

        Service::AM::FrontendAppletParameters params{
            .applet_id = Service::AM::AppletId::Application,
            .launch_type = Service::AM::LaunchType::FrontendInitiated,
        };
        const auto result = system.Load(window, game.fileSystemRepresentation, params);
        if (result != Core::SystemResultStatus::Success) {
            LOG_ERROR(Frontend, "iOS homebrew load returned {}", static_cast<u32>(result));
            return [NSString stringWithFormat:NSLocalizedString(@"Could not start homebrew (error %u).", nil),
                                              static_cast<u32>(result)];
        }

        system.RegisterExitCallback([this] { Stop(); });
        system.GPU().Start();
        system.GetCpuManager().OnGpuReady();
        LOG_INFO(Frontend, "iOS homebrew session started");
        onStarted();

        std::unique_lock lock{mutex};
        while (!stopped) {
            const bool shouldRun = !paused;
            auto controller = std::exchange(pendingController, std::nullopt);
            lock.unlock();
            if (!shouldRun || controller) {
                system.Pause();
            }
            if (controller) {
                Settings::values.players.GetValue()[0] = std::move(*controller);
                system.HIDCore().GetEmulatedControllerByIndex(0)->ReloadFromSettings();
            }
            if (shouldRun) {
                system.Run();
            }
            LOG_INFO(Frontend, "iOS homebrew session {}", shouldRun ? "running" : "paused");
            lock.lock();
            wake.wait(lock, [&] { return stopped || paused == shouldRun || pendingController; });
        }
        lock.unlock();

        system.Pause();
        system.ShutdownMainProcess();
        Common::Log::Stop();
        return NSLocalizedString(@"Session ended.", nil);
    } catch (const std::exception& error) {
        LOG_ERROR(Frontend, "iOS emulation session failed: {}", error.what());
        if (system.IsPoweredOn()) {
            system.Pause();
            system.ShutdownMainProcess();
        }
        return NSLocalizedString(@"Emulation stopped unexpectedly. See the emulator log for details.", nil);
    }
}

void Session::Stop() {
    {
        std::scoped_lock lock{mutex};
        stopped = true;
    }
    wake.notify_one();
}

void Session::SetPaused(bool value) {
    {
        std::scoped_lock lock{mutex};
        paused = value;
    }
    wake.notify_one();
}

void Session::SetController(Settings::PlayerInput player) {
    {
        std::scoped_lock lock{mutex};
        pendingController = std::move(player);
    }
    wake.notify_one();
}

} // namespace IOS
