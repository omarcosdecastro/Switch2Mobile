<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# Switch2Mobile

Play Switch homebrew on Android. Pick from [20 games](./library/README.md) or open your own file.

## ⬇ Download Preview 5

| Your device | Install one APK |
| --- | --- |
| **Android 13 or later** | **[Download Android APK](https://github.com/omarcosdecastro/Switch2Mobile/releases/download/v0.1.0-preview.5/Switch2Mobile-Android-arm64.apk)** |
| **Android 10–12** | **[Download Legacy APK](https://github.com/omarcosdecastro/Switch2Mobile/releases/download/v0.1.0-preview.5/Switch2Mobile-Android-Legacy-arm64.apk)** |

Both APKs are debug-signed previews for ARM64. Already using Legacy? Keep the Legacy APK to update your existing library, even on Android 13 or later.

Open the APK, tap **Install**, then launch Switch2Mobile. The app sets up its folders automatically.

[Installation guide](./docs/user/MobileInstall.mdx) · [Release notes](https://github.com/omarcosdecastro/Switch2Mobile/releases/tag/v0.1.0-preview.5) · [SHA-256](https://github.com/omarcosdecastro/Switch2Mobile/releases/download/v0.1.0-preview.5/SHA256SUMS) · [iPhone and iPad](./docs/user/MobileInstall.mdx#iphone-and-ipad) · [Português](README.pt-BR.md)

<details>
<summary>Scan a QR code to download on your phone</summary>

| Android 13+ | Android 10–12 or existing Legacy users |
| --- | --- |
| [![QR code for the Android APK](assets/mobile/android-download-qr.png)](https://github.com/omarcosdecastro/Switch2Mobile/releases/download/v0.1.0-preview.5/Switch2Mobile-Android-arm64.apk) | [![QR code for the Legacy APK](assets/mobile/android-legacy-download-qr.png)](https://github.com/omarcosdecastro/Switch2Mobile/releases/download/v0.1.0-preview.5/Switch2Mobile-Android-Legacy-arm64.apk) |

</details>

![Switch2Mobile wordmark, original racing-stripe symbol and a handheld controller](assets/mobile/switch2mobile.jpg)

## What's new in Preview 5

- **Play offline.** Open **Games → Homebrew** and choose a title marked **On device**. Tap **Play** to check the saved file and launch it.
- **Repair a damaged copy.** Choose **Download again**. The app verifies the replacement before changing the saved file. Your game saves stay in place.
- **Manage transfers.** Follow progress when the file size is known. Tap **Cancel** to discard an unfinished transfer.
- **Keep your folders.** Reconnect removable storage and refresh **Games**. The app remembers your folder even when the drive is offline.

**[🎮 Try the sample](./examples/mobile-smoke/README.md)** · [Android](./docs/build/Android.mdx) · [iOS](./docs/build/iOS.mdx) · [Agent guide](./docs/build/MobileAutomation.mdx)

## Platform support and limitations

| Target | What you can do | Recorded checks across previews |
| --- | --- | --- |
| **Android 13+ · ARM64** | Choose a game folder, launch a homebrew title from your library and use Vulkan. | Four CPU test cases passed on an Android 16 emulator with 16 KiB pages and SwiftShader. |
| **Android Legacy · ARM64** | Use a separate library on Android 10 or later. | A Preview 5 development build passed the catalog, import, document and metadata checks on an Android 13 emulator. |
| **iOS Simulator · Apple silicon** | Open an unencrypted `.nro`, run guest code and read its output in the log. | Four guest CPU cases matched the reference results. The Simulator uses the null renderer. |
| **iPhone and iPad · iOS 17+** | Build the UIKit app with MoltenVK for Metal. Installation requires development signing. Dynarmic needs executable memory in the app process. | The ARM64 device build linked. Physical-device rendering and performance still need testing. |

The [recorded guest output](./docs/mobile-checks.json) includes each test file’s hash and expected values. Commercial game compatibility, frame rates, audio quality and battery life are open questions.

## Download games or bring your own

The Android catalog includes **Blockamok Remix**, **Snake (samjones246)** and **2048**. On Android, open **Games → Homebrew** and search for a game. Select a title to see its download size, publisher and compatibility note. Tap **Download**, then open the saved title in **Games**. The app downloads only the title you confirm.

Android also imports the verified NRO from selected publisher ZIPs. On iOS, direct NRO downloads are under **Homebrew Library → Switch2Mobile catalog**.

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

## Architecture

![Android and iOS share the emulation core. Android uses Vulkan, iPhone and iPad use MoltenVK, and Simulator uses a null renderer.](assets/mobile/session.svg)

On a host with 16 KiB pages, the CPU uses Dynarmic and guest page tables. Android keeps the same package ID across the fork rename, so an update signed with the same key can reuse the app's data.

## For developers and coding agents

Start with the [agent index](./llms.txt) for build commands and source entry points. Run the offline tool tests from the repository root with Python 3.

```sh
python3 -I -m unittest discover -s tools/mobile -p 'test_*.py'
```

| Task | Start here |
| --- | --- |
| Build, install and verify a mobile target | [Mobile automation guide](./docs/build/MobileAutomation.mdx) |
| Test library recovery and concurrent metadata reads | [Android tests](./docs/build/Android.mdx#test-library-recovery-on-android) · [Apple tests](./docs/build/iOS.mdx#test-library-recovery-on-macos) |
| Check the native libraries in an Android APK | [Offline alignment checker](./tools/mobile/check_apk_alignment.py) |
| Trace an import or session lifecycle | [UIKit frontend](./src/ios/) · [Android frontend](./src/android/app/src/main/) |
| Prepare a contribution | [Repository instructions](./AGENTS.md) · [AI policy](./docs/policies/AI.mdx) · [Contributing](./CONTRIBUTING.md) · [Private security reports](./SECURITY.md) |

For a compatibility report, include the device and OS, build revision, renderer, homebrew version, steps and the first relevant log message. Remove personal file paths before sharing logs. [Report a mobile issue](https://github.com/omarcosdecastro/Switch2Mobile/issues/new/choose)

## Credits and licence

Djihad Mahboubi started Eglantine, which derives from Eden, Yuzu and Sudachi. Switch2Mobile is an independent fork. Nintendo has no affiliation with this project. Bring your own homebrew. [Upstream project](https://github.com/Eglantine-Community/Eglantine) · [GPL-3.0-or-later](./LICENSE.txt) · [Third-party licences](./LICENSES/)
