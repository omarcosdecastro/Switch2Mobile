<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
![Switch2Mobile wordmark, original racing-stripe symbol and a handheld controller](assets/mobile/switch2mobile.jpg)

# Switch2Mobile

## [⬇ Download the Android APK](https://github.com/omarcosdecastro/Switch2Mobile/releases/download/v0.1.0-preview.1/Switch2Mobile-Android-arm64.apk)

**Android 13 or later · ARM64 · signed debug preview**
Open the APK on your Android device to install Switch2Mobile. [QR code for your phone](./assets/mobile/android-download-qr.png) · [Release notes and SHA-256](https://github.com/omarcosdecastro/Switch2Mobile/releases/tag/v0.1.0-preview.1) · [Português](README.pt-BR.md)

Play homebrew from the [game catalog](./library/README.md) or bring your own file. Android uses Vulkan. The iOS developer preview uses UIKit and supports testing guest code on an Apple silicon Simulator.

**[🎮 Try the sample](./examples/mobile-smoke/README.md)** · [Android](./docs/build/Android.mdx) · [iOS](./docs/build/iOS.mdx) · [Agent guide](./docs/build/MobileAutomation.mdx)

## Pick your platform

| Target | What you can do | What has run |
| --- | --- | --- |
| **Android 13+ · ARM64** | Choose a game folder, launch a homebrew title from your library and use Vulkan. | Four CPU test cases passed on an Android 16 emulator with 16 KiB pages and SwiftShader. |
| **iOS Simulator · Apple silicon** | Open an unencrypted `.nro`, run guest code and read its output in the log. | The same four cases matched the reference results. The Simulator uses the null renderer. |
| **iPhone and iPad · iOS 17+** | Build the UIKit app with MoltenVK for Metal. Installation requires development signing. Dynarmic needs executable memory in the app process. | The ARM64 device build linked. Physical-device rendering and performance still need testing. |

The [recorded guest output](./docs/mobile-checks.json) includes each test file’s hash and expected values. Commercial game compatibility, frame rates, audio quality and battery life are open questions.

## Download games or bring your own

On Android, open **Games → Homebrew**. On iOS, open **Homebrew Library → Switch2Mobile catalog**. The catalog lists **2048**, **Mice Breeder** and a small diagnostic. Select a title to review its publisher and compatibility note, then choose **Download**. Open your saved copy when you want to play.

For your own collection, add a local NRO or paste a direct HTTPS link. You can also add a local JSON catalog or subscribe to its HTTPS address. The built-in catalog checks each download against its published SHA-256. [Games and source format](./library/README.md)

## Quick start

Open [mobile-smoke.nro](./examples/mobile-smoke/mobile-smoke.nro). The library lists it as **Switch2Mobile CPU Smoke**. It writes `SWITCH2MOBILE_GUEST_OK` to the emulator log and exits. A quick return to the library is expected. A homebrew program that draws a scene is a better choice for checking graphics.

1. **Install the app.** Use the [Android APK](https://github.com/omarcosdecastro/Switch2Mobile/releases/download/v0.1.0-preview.1/Switch2Mobile-Android-arm64.apk) or follow the [Apple silicon build instructions](./docs/build/iOS.mdx). The [Android build guide](./docs/build/Android.mdx) covers building from source.
2. **Open a file.** On Android, put your `.nro` in a folder, grant access through the system picker and tap the title. On iOS, tap **Open Homebrew** and choose the file in Files. The iOS importer accepts files up to 256 MiB.
3. **Check the result.** Match the guest message to the sample guide. For a longer iOS session, use **Stop** to return to the picker.

| Android · homebrew catalog | iOS Simulator · available games |
| --- | --- |
| ![Homebrew catalog with 2048, Mice Breeder and the CPU smoke test](assets/mobile/android-library.png) | ![iOS homebrew catalog with publisher compatibility notes](assets/mobile/ios-library.png) |

## Controls and effects

On Android, open **Post-Processing Effects** to build a chain or save a preset. Try **CRT**, **Scanlines** or **CelShading** with homebrew that draws to the screen. All 23 bundled effects compiled in the Android emulator test.

On iOS, the first available SDL gamepad controls player one. The app keeps that controller when a second one connects, and looks for another when it disconnects. Switching away from the app pauses the guest. Returning to the app resumes it.

## Inside a homebrew session

![Android and iOS share the emulation core. Android uses Vulkan, iPhone and iPad use MoltenVK, and Simulator uses a null renderer.](assets/mobile/session.svg)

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
