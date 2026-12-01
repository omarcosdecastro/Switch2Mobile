<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
![Switch2Mobile, with an illustrated handheld controller and an original mountain landscape](assets/mobile/switch2mobile.jpg)

# Switch2Mobile

Open your own Switch homebrew on Android, or follow it from launch to exit in an iOS Simulator. Switch2Mobile brings the Eglantine emulator core to phones. The Android app has a game library and a Vulkan renderer. The iOS developer preview opens one homebrew file at a time from Files.

**[🎮 Try the sample](./examples/mobile-smoke/README.md)** · [Android](./docs/build/Android.mdx) · [iOS](./docs/build/iOS.mdx) · [Agent guide](./docs/build/MobileAutomation.mdx) · [Português](README.pt-BR.md)

## Pick your platform

| Target | What you can do | What has run |
| --- | --- | --- |
| **Android 13+ · ARM64** | Choose a game folder, launch a homebrew title from your library and use Vulkan. | Four CPU test cases passed on an Android 16 emulator with 16 KiB pages and SwiftShader. |
| **iOS Simulator · Apple silicon** | Open an unencrypted `.nro`, run guest code and read its output in the log. | The same four cases matched the reference results. The Simulator uses the null renderer. |
| **iPhone and iPad · iOS 17+** | Build the UIKit app with MoltenVK for Metal. Installation requires development signing. Dynarmic needs executable memory in the app process. | The ARM64 device build linked. Physical-device rendering and performance still need testing. |

The [recorded guest output](./docs/mobile-checks.json) includes each test file’s hash and expected values. Commercial game compatibility, frame rates, audio quality and battery life are open questions.

## Quick start

Open [mobile-smoke.nro](./examples/mobile-smoke/mobile-smoke.nro). The library lists it as **Switch2Mobile CPU Smoke**. It writes `SWITCH2MOBILE_GUEST_OK` to the emulator log and exits. A quick return to the library is expected. A homebrew program that draws a scene is a better choice for checking graphics.

1. **Build the app.** Follow the [Android Studio or Gradle instructions](./docs/build/Android.mdx) or the [Apple silicon build instructions](./docs/build/iOS.mdx). This mobile preview is distributed here as source.
2. **Open a file.** On Android, put your `.nro` in a folder, grant access through the system picker and tap the title. On iOS, tap **Open Homebrew** and choose the file in Files. The iOS importer accepts files up to 256 MiB.
3. **Check the result.** Match the guest message to the sample guide. For a longer iOS session, use **Stop** to return to the picker.

| Android · sample in the library | iOS Simulator · sample finished |
| --- | --- |
| ![Switch2Mobile library with the CPU smoke sample](assets/mobile/android-library.png) | ![Session ended above the Open Homebrew button](assets/mobile/ios-session.png) |

## Controls and effects

On Android, open **Post-Processing Effects** to build a chain or save a preset. Try **CRT**, **Scanlines** or **CelShading** with homebrew that draws to the screen. All 23 bundled effects compiled in the Android emulator test.

On iOS, the first available SDL gamepad controls player one. The app keeps that controller when a second one connects, and looks for another when it disconnects. Switching away from the app pauses the guest. Returning to the app resumes it.

## Inside a homebrew session

![Android and iOS share the Eglantine core. Android uses Vulkan, iPhone and iPad use MoltenVK, and Simulator uses a null renderer.](assets/mobile/session.svg)

On a host with 16 KiB pages, the CPU uses Dynarmic and guest page tables. Android keeps the same package ID across the fork rename, so an update signed with the same key can reuse the app's data.

## For developers and coding agents

Start with the [agent index](./llms.txt) for build commands, source entry points and verification.

| Task | Start here |
| --- | --- |
| Build, install and verify a mobile target | [Mobile automation guide](./docs/build/MobileAutomation.mdx) |
| Check the native libraries in an Android APK | [Offline alignment checker](./tools/mobile/check_apk_alignment.py) |
| Trace an import or session lifecycle | [UIKit frontend](./src/ios/) · [Android frontend](./src/android/app/src/main/) |
| Prepare a contribution | [Repository instructions](./AGENTS.md) · [AI policy](./docs/policies/AI.mdx) · [Contributing](./CONTRIBUTING.md) · [Private security reports](./SECURITY.md) |

For a compatibility report, include the device and OS, build revision, renderer, homebrew version, steps and the first relevant log message. Remove personal file paths before sharing logs. [Report a mobile issue](https://github.com/omarcosdecastro/Switch2Mobile/issues/new/choose)

## Credits and licence

Djihad Mahboubi started Eglantine, which derives from Eden, Yuzu and Sudachi. Switch2Mobile is an independent fork. Nintendo has no affiliation with this project. Bring your own homebrew. [Upstream project](https://github.com/Eglantine-Community/Eglantine) · [GPL-3.0-or-later](./LICENSE.txt) · [Third-party licences](./LICENSES/)
