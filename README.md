<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
![Switch2Mobile wordmark, original racing-stripe symbol and a handheld controller](assets/mobile/switch2mobile.jpg)

# Switch2Mobile

## [⬇ Download the Android APK](https://github.com/omarcosdecastro/Switch2Mobile/releases/download/v0.1.0-preview.4/Switch2Mobile-Android-arm64.apk)

**Android 13 or later · ARM64 · signed debug preview**

Download the APK, tap **Install**, then open Switch2Mobile. The app creates its folders and opens **Games**. [Android 10–12](./docs/user/MobileInstall.mdx#android-10-to-12) · [iPhone and iPad](./docs/user/MobileInstall.mdx#iphone-and-ipad) · [QR code](./assets/mobile/android-download-qr.png) · [Português](README.pt-BR.md)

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

Preview 4 offers 20 games on Android, including **Blockamok Remix**, **Snake (samjones246)** and **2048**. On Android, open **Games → Homebrew** and search for a game. Select a title to see its download size, publisher and compatibility note. Tap **Download**, then open the saved title in **Games**. The app downloads only the title you confirm. Android also imports the verified NRO from selected publisher ZIPs. On iOS, direct NRO downloads are under **Homebrew Library → Switch2Mobile catalog**.

Already using an earlier preview? Choose **Homebrew → Catalog sources → Refresh the current catalog**. [Browse the games and their Android test results](./library/README.md)

For your own collection, add a local NRO or paste a direct HTTPS link. You can also add a local JSON catalog or subscribe to its HTTPS address. The built-in catalog checks each download against its published SHA-256. [Games and source format](./library/README.md)

## Quick start

**Already have a file?** Use **Games → Open file** on Android or **Open Homebrew** on iPhone and iPad. You can open a large local file where it is stored. See the [installation guide](./docs/user/MobileInstall.mdx) for formats and device requirements.

**Trying the emulator first?** Use **Homebrew → Run offline CPU test** on Android or **Run CPU Check** on iPhone and iPad. For graphics and controls, try **2048** from the Android catalog.

| Android · homebrew catalog | iOS Simulator · available games |
| --- | --- |
| ![Search and select a game from the Switch2Mobile catalog on Android](assets/mobile/android-library.png) | ![iOS homebrew catalog with publisher compatibility notes](assets/mobile/ios-library.png) |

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
