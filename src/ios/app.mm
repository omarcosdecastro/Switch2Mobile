// SPDX-FileCopyrightText: Copyright 2026 Eglantine contributors
// SPDX-License-Identifier: GPL-3.0-or-later

#define VMA_IMPLEMENTATION
#include "video_core/vulkan_common/vma.h"

#import <QuartzCore/CAMetalLayer.h>
#import <TargetConditionals.h>
#import <UIKit/UIKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

#define SDL_MAIN_HANDLED
#include <SDL3/SDL.h>
#include <SDL3/SDL_main.h>

#include <algorithm>
#include <memory>
#include <mutex>

#include "common/fs/fs.h"
#include "common/fs/path_util.h"
#include "common/logging.h"
#include "common/settings.h"
#include "input_common/drivers/touch_screen.h"
#include "input_common/main.h"
#include "ios/controller.h"
#include "ios/homebrew.h"
#include "ios/library_controller.h"
#include "ios/session.h"

namespace {

dispatch_queue_t EmulationQueue() {
    static dispatch_queue_t queue = dispatch_queue_create("eglantine.ios.session", DISPATCH_QUEUE_SERIAL);
    return queue;
}

InputCommon::InputSubsystem& Inputs() {
    static InputCommon::InputSubsystem inputs;
    return inputs;
}

} // namespace

@interface GameSurface : UIView
@end

@implementation GameSurface
+ (Class)layerClass {
    return CAMetalLayer.class;
}

- (void)sendTouches:(NSSet<UITouch*>*)touches {
    const CGSize size = self.bounds.size;
    if (size.width <= 0 || size.height <= 0) {
        return;
    }
    auto& screen = *Inputs().GetTouchScreen();
    for (UITouch* touch in touches) {
        const auto finger = reinterpret_cast<std::size_t>((__bridge void*)touch);
        if (touch.phase == UITouchPhaseEnded || touch.phase == UITouchPhaseCancelled) {
            screen.TouchReleased(finger);
            continue;
        }
        const CGPoint point = [touch locationInView:self];
        const float x = std::clamp(static_cast<float>(point.x / size.width), 0.0f, 1.0f);
        const float y = std::clamp(static_cast<float>(point.y / size.height), 0.0f, 1.0f);
        if (touch.phase == UITouchPhaseBegan) {
            screen.TouchPressed(x, y, finger);
        } else {
            screen.TouchMoved(x, y, finger);
        }
    }
}

- (void)touchesBegan:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)event {
    [self sendTouches:touches];
}

- (void)touchesMoved:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)event {
    [self sendTouches:touches];
}

- (void)touchesEnded:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)event {
    [self sendTouches:touches];
}

- (void)touchesCancelled:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)event {
    [self sendTouches:touches];
}
@end

@interface HomebrewController : UIViewController <UIDocumentPickerDelegate>
- (void)openHomebrew:(NSURL*)url;
- (void)setSessionPaused:(BOOL)paused;
- (void)stopSession;
@end

@implementation HomebrewController {
    std::shared_ptr<IOS::Session> _session;
    UILabel* _status;
    UIButton* _openButton;
    UIButton* _stopButton;
    UIButton* _libraryButton;
    UIButton* _checkButton;
    GameSurface* _surface;
    CADisplayLink* _inputTimer;
    BOOL _paused;
    BOOL _runningCheck;
    IOS::ControllerMapping _mapping;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.title = @"Switch2Mobile";
    self.view.backgroundColor = UIColor.systemBackgroundColor;

    _status = [[UILabel alloc] init];
    _status.text = NSLocalizedString(@"Choose a game from the library, open an NRO from Files, or run the bundled CPU check.", nil);
    _status.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    _status.adjustsFontForContentSizeCategory = YES;
    _status.numberOfLines = 0;
    _status.accessibilityIdentifier = @"session-status";

    UIButtonConfiguration* open = [UIButtonConfiguration filledButtonConfiguration];
    open.title = NSLocalizedString(@"Open Homebrew", nil);
    _openButton = [UIButton buttonWithConfiguration:open primaryAction:nil];
    _openButton.accessibilityIdentifier = @"open-homebrew";
    [_openButton addTarget:self action:@selector(chooseHomebrew) forControlEvents:UIControlEventTouchUpInside];

    UIButtonConfiguration* library = [UIButtonConfiguration borderedButtonConfiguration];
    library.title = NSLocalizedString(@"Homebrew Library", nil);
    _libraryButton = [UIButton buttonWithConfiguration:library primaryAction:nil];
    _libraryButton.accessibilityIdentifier = @"homebrew-library";
    [_libraryButton addTarget:self action:@selector(showLibrary) forControlEvents:UIControlEventTouchUpInside];

    UIButtonConfiguration* check = [UIButtonConfiguration plainButtonConfiguration];
    check.title = NSLocalizedString(@"Run CPU Check", nil);
    _checkButton = [UIButton buttonWithConfiguration:check primaryAction:nil];
    _checkButton.accessibilityIdentifier = @"run-cpu-check";
    [_checkButton addTarget:self action:@selector(runCPUCheck) forControlEvents:UIControlEventTouchUpInside];

    UIButtonConfiguration* stop = [UIButtonConfiguration borderedButtonConfiguration];
    stop.title = NSLocalizedString(@"Stop", nil);
    _stopButton = [UIButton buttonWithConfiguration:stop primaryAction:nil];
    _stopButton.accessibilityIdentifier = @"stop-session";
    _stopButton.hidden = YES;
    [_stopButton addTarget:self action:@selector(stopSession) forControlEvents:UIControlEventTouchUpInside];

    _surface = [[GameSurface alloc] init];
    _surface.backgroundColor = UIColor.blackColor;
    _surface.multipleTouchEnabled = YES;
    _surface.hidden = YES;
    CAMetalLayer* layer = (CAMetalLayer*)_surface.layer;
    layer.drawableSize = CGSizeMake(1280, 720);

    UIStackView* controls = [[UIStackView alloc] initWithArrangedSubviews:@[_status, _libraryButton, _openButton, _checkButton, _stopButton]];
    controls.axis = UILayoutConstraintAxisVertical;
    controls.spacing = 12;
    controls.translatesAutoresizingMaskIntoConstraints = NO;
    _surface.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:controls];
    [self.view addSubview:_surface];

    UILayoutGuide* safe = self.view.safeAreaLayoutGuide;
    UILayoutGuide* readable = self.view.readableContentGuide;
    NSLayoutConstraint* surfaceWidth = [_surface.widthAnchor constraintEqualToAnchor:safe.widthAnchor];
    surfaceWidth.priority = UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[
        [controls.leadingAnchor constraintEqualToAnchor:readable.leadingAnchor],
        [controls.trailingAnchor constraintEqualToAnchor:readable.trailingAnchor],
        [controls.topAnchor constraintEqualToAnchor:safe.topAnchor constant:12],
        [_surface.topAnchor constraintGreaterThanOrEqualToAnchor:controls.bottomAnchor constant:12],
        [_surface.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
        [_surface.centerXAnchor constraintEqualToAnchor:safe.centerXAnchor],
        [_surface.widthAnchor constraintLessThanOrEqualToAnchor:safe.widthAnchor],
        [_surface.widthAnchor constraintEqualToAnchor:_surface.heightAnchor multiplier:16.0 / 9.0],
        surfaceWidth,
    ]];
}

- (void)runCPUCheck {
    _runningCheck = YES;
    [self openHomebrew:[NSBundle.mainBundle URLForResource:@"mobile-smoke" withExtension:@"nro"]];
}

- (void)showLibrary {
    LibraryController* library = [[LibraryController alloc] init];
    __weak HomebrewController* owner = self;
    library.openGame = ^(NSURL* url) {
        [owner.navigationController popToRootViewControllerAnimated:NO];
        [owner openHomebrew:url];
    };
    [self.navigationController pushViewController:library animated:YES];
}

- (void)chooseHomebrew {
    UTType* type = [UTType typeWithIdentifier:@"io.github.omarcosdecastro.eglantine.nro"];
    if (!type) {
        return;
    }
    UIDocumentPickerViewController* picker =
        [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[type] asCopy:NO];
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController*)controller
 didPickDocumentsAtURLs:(NSArray<NSURL*>*)urls {
    if (urls.firstObject) {
        [self openHomebrew:urls.firstObject];
    }
}

- (void)openHomebrew:(NSURL*)url {
    [self loadViewIfNeeded];
    if (_session) {
        _status.text = NSLocalizedString(@"Stop the current session before opening another file.", nil);
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, _status.text);
        return;
    }
    auto session = std::make_shared<IOS::Session>();
    _session = session;
    SDL_PumpEvents();
    [self updateController:YES];
    session->SetPaused(_paused);
    _openButton.hidden = YES;
    _libraryButton.hidden = YES;
    _checkButton.hidden = YES;
    _stopButton.hidden = NO;
    _stopButton.enabled = YES;
    _status.text = NSLocalizedString(@"Opening homebrew…", nil);

#ifdef EGLANTINE_IOS_METAL
    _surface.hidden = NO;
    [self.view layoutIfNeeded];
#endif
    CAMetalLayer* layer = (CAMetalLayer*)_surface.layer;
    __weak HomebrewController* owner = self;
    dispatch_async(EmulationQueue(), ^{
        @autoreleasepool {
            __block NSString* status = nil;
            NSError* error = nil;
            if (!ReadHomebrew(url, &error, ^BOOL(NSURL* readable, uint64_t size, NSError**) {
                LOG_INFO(Frontend, "Opening iOS NRO in place ({} bytes)", size);
                status = session->Run(readable, layer, ^{
                    dispatch_async(dispatch_get_main_queue(), ^{ [owner sessionStarted]; });
                });
                return YES;
            })) {
                status = error.localizedDescription;
            }
            dispatch_async(dispatch_get_main_queue(), ^{ [owner sessionEnded:status]; });
        }
    });
}

- (void)sessionStarted {
    if (!_stopButton.enabled) {
        return;
    }
#ifdef EGLANTINE_IOS_METAL
    _status.text = NSLocalizedString(@"Homebrew running.", nil);
#else
    _status.text = NSLocalizedString(@"Homebrew running without graphics in Simulator.", nil);
#endif
    _inputTimer = [CADisplayLink displayLinkWithTarget:self selector:@selector(pumpInput)];
    _inputTimer.paused = _paused;
    [_inputTimer addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

- (void)sessionEnded:(NSString*)status {
    [_inputTimer invalidate];
    _inputTimer = nil;
    Inputs().GetTouchScreen()->ReleaseAllTouch();
    _surface.hidden = YES;
    _session.reset();
    _stopButton.hidden = YES;
    _openButton.hidden = NO;
    _libraryButton.hidden = NO;
    _checkButton.hidden = NO;
    if (_runningCheck && _stopButton.enabled && [status isEqual:NSLocalizedString(@"Session ended.", nil)]) {
        status = NSLocalizedString(@"CPU check completed.", nil);
    }
    _runningCheck = NO;
    _status.text = status ?: NSLocalizedString(@"Could not open homebrew.", nil);
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, _status.text);
}

- (void)pumpInput {
    SDL_Event event;
    bool changed = false;
    bool remapped = false;
    while (SDL_PollEvent(&event)) {
        changed |= event.type == SDL_EVENT_JOYSTICK_ADDED || event.type == SDL_EVENT_JOYSTICK_REMOVED;
        remapped |= event.type == SDL_EVENT_GAMEPAD_REMAPPED;
    }
    if (changed || remapped) {
        [self updateController:remapped];
    }
}

- (void)updateController:(BOOL)force {
    if (_session) {
        if (auto player = _mapping.Update(Inputs(), force)) {
            _session->SetController(std::move(*player));
        }
    }
}

- (void)setSessionPaused:(BOOL)paused {
    _paused = paused;
    _inputTimer.paused = paused;
    if (_session) {
        if (paused) {
            Inputs().GetTouchScreen()->ReleaseAllTouch();
        }
        _session->SetPaused(paused);
    }
}

- (void)stopSession {
    if (_session) {
        _stopButton.enabled = NO;
        _status.text = NSLocalizedString(@"Stopping homebrew…", nil);
        _session->Stop();
    }
}
@end

@interface EglantineScene : UIResponder <UIWindowSceneDelegate>
@property(strong, nonatomic) UIWindow* window;
@end

@implementation EglantineScene {
    HomebrewController* _controller;
}

- (void)scene:(UIScene*)scene willConnectToSession:(UISceneSession*)session
       options:(UISceneConnectionOptions*)options {
    static std::once_flag initialized;
    std::call_once(initialized, [] {
        NSFileManager* files = NSFileManager.defaultManager;
        NSURL* support = [files URLsForDirectory:NSApplicationSupportDirectory
                                       inDomains:NSUserDomainMask].firstObject;
        NSError* directoryError = nil;
        if (![files createDirectoryAtURL:support withIntermediateDirectories:YES
                               attributes:nil error:&directoryError]) {
            NSLog(@"Eglantine could not create Application Support: %@", directoryError.localizedDescription);
        }
        Common::FS::SetAppDirectory(support.fileSystemRepresentation);
        Common::Log::Initialize();
        const auto& playTime = Common::FS::GetEdenPath(Common::FS::EdenPath::PlayTimeDir);
        if (!Common::FS::IsDir(playTime) && !Common::FS::CreateDir(playTime)) {
            LOG_WARNING(Frontend, "Could not create the play time directory");
        }
#if TARGET_OS_SIMULATOR
        Common::Log::SetColorConsoleBackendEnabled(true);
#endif
        Common::Log::Start();
        Settings::values.udp_input_servers.SetValue("");
        Settings::values.enable_joycon_driver.SetValue(false);
        Settings::values.touchscreen.enabled = true;
        Settings::values.touchscreen.diameter_x = 90;
        Settings::values.touchscreen.diameter_y = 90;
        SDL_InitSubSystem(SDL_INIT_GAMEPAD);
        Inputs().Initialize();
    });
    _controller = [[HomebrewController alloc] init];
    [_controller setSessionPaused:scene.activationState != UISceneActivationStateForegroundActive];
    self.window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene*)scene];
    self.window.rootViewController = [[UINavigationController alloc] initWithRootViewController:_controller];
    [self.window makeKeyAndVisible];
    if (options.URLContexts.count) {
        [self scene:scene openURLContexts:options.URLContexts];
    } else if ([NSProcessInfo.processInfo.arguments containsObject:@"--cpu-check"]) {
        [_controller runCPUCheck];
    }
#if TARGET_OS_SIMULATOR
    else {
        NSArray<NSString*>* args = NSProcessInfo.processInfo.arguments;
        const NSUInteger flag = [args indexOfObject:@"--homebrew"];
        if (flag != NSNotFound && flag + 1 < args.count) {
            NSString* name = args[flag + 1];
            if ([name isEqualToString:name.lastPathComponent] &&
                [name.pathExtension.lowercaseString isEqualToString:@"nro"]) {
                NSURL* documents = [NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory
                                                                        inDomains:NSUserDomainMask].firstObject;
                [_controller openHomebrew:[documents URLByAppendingPathComponent:name]];
            }
        }
    }
#endif
}

- (void)scene:(UIScene*)scene openURLContexts:(NSSet<UIOpenURLContext*>*)contexts {
    NSURL* url = contexts.anyObject.URL;
    if (url) {
        [_controller.navigationController popToRootViewControllerAnimated:NO];
        [_controller openHomebrew:url];
    }
}

- (void)sceneWillResignActive:(UIScene*)scene {
    [_controller setSessionPaused:YES];
}

- (void)sceneDidBecomeActive:(UIScene*)scene {
    [_controller setSessionPaused:NO];
}

- (void)sceneDidDisconnect:(UIScene*)scene {
    [_controller stopSession];
}
@end

@interface EglantineApp : UIResponder <UIApplicationDelegate>
@end

@implementation EglantineApp
@end

int main(int argc, char* argv[]) {
    @autoreleasepool {
        SDL_SetMainReady();
        return UIApplicationMain(argc, argv, nil, NSStringFromClass(EglantineApp.class));
    }
}
