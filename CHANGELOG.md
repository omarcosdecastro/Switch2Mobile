# Changelog

## [0.1.0-preview.5] · Switch2Mobile · 2026-12-11

- Android marks games stored on the device and offers offline play from the catalog. Downloading a damaged game again repairs the saved copy after verification.
- Transfers can be canceled. The progress bar tracks transfers with a known size.
- The library keeps disconnected folders, groups refresh requests and reads file lengths from open descriptors when providers omit the size.
- The Vulkan scheduler falls back to fences if the driver reports timeline semaphore support but omits the commands the scheduler needs.
- Android limits the native metadata cache to 512 entries and 16 MiB of encoded icons. Concurrent readers keep valid snapshots during a library refresh.
- File operations avoid overwriting an existing name. The loader rejects NROs with a truncated program image.
- The Apple source build now prefers the newest catalog revision, reports damaged records and restores missing game files on reimport.
- Added Android instrumentation, a native cache stress test and Apple Foundation tests.

For an in-place Android update, use the APK for the installed variant. Legacy and the standard app have separate data.

## Upstream history

The sections below track the upstream desktop project. Its version script uses the original headings.

## [Unreleased]`; `tools/ci/bump-version.sh` turns them into a version section.

## [Unreleased]

- Added Translations to builds
- Added OOT Compatibility
- Fixed OOT Floating Trees
- Improved MKW Performances by a lot (got 25->45 fps on my low end build)
- Added StarFox Compatibility
- Less shader rebuilds
- Changed dir from eden to eglantine
- Overall better performances and fixes
- Fixed Closing Software dialog's theme.
- Upgraded MacOS runner to 26
- Upgraded Windows runner to 2025
- Upgraded Non-Builder runners to 26.04
- Added Nix Builds
- General performance fixes
- A random bullet point to trigger ci

## [0.1.0]

- Initial release candidate
