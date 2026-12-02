# Switch2Mobile homebrew catalog

The [catalog](./catalog.json) links directly to publishers' NRO downloads. It includes two games for the original Switch and a CPU diagnostic. File verification covers the NRO header, size and SHA-256. Check the compatibility field for each entry before choosing a game.

| Title | Type | Release | Bytes | Project license and credits |
| --- | --- | --- | ---: | --- |
| 2048 | Sliding-tile puzzle | [1.1.0](https://github.com/BernardoGiordano/2048/releases/tag/1.1.0) | 1,365,830 | [Bernardo Giordano's MIT-licensed port](https://github.com/BernardoGiordano/2048/blob/d282ee4e5e77475b33606c7b994ad2629d78c795/LICENSE) |
| Mice Breeder | Text-based simulation | [Publisher release](https://github.com/ELY3M/Mice-Breeder-for-switch/releases/tag/09-22-2026-01.51.03.AM) | 220,448 | [Project source and MIT licence](https://github.com/ELY3M/Mice-Breeder-for-switch/tree/f6529e19f3d32921afa44a68821c0e46e2d299eb) |
| Switch2Mobile CPU Smoke | Diagnostic | [Example and generator](../examples/mobile-smoke/README.md) | 28,728 | Switch2Mobile's original AArch64 sample, released under [CC0-1.0](../LICENSES/CC0-1.0.txt). It logs `SWITCH2MOBILE_GUEST_OK` and exits. A blank screen is expected. |

## Android play check

![2048 running with the touch controls and three tiles on the board](../assets/mobile/2048-android.png)

On an Android 16 ARM64 emulator with SwiftShader, tapping B started a round of 2048. A tap on the left D-pad moved two tiles and spawned a third. This verifies rendering and that input on this configuration. The game and its artwork belong to their respective authors. [2048 port and credits](https://github.com/BernardoGiordano/2048/tree/d282ee4e5e77475b33606c7b994ad2629d78c795)

Mice Breeder also rendered on the same Android emulator. The on-screen A button advanced from the introduction to the first month and displayed inventory and funds. Both checks used software Vulkan. Physical-device performance and iOS gameplay remain unverified.

We also tested [Snakey NX 0.4.0](https://github.com/Teddy312/Snakey-NX/releases/tag/Snakey_NX-0.4.0). Its guest process exited before we observed a frame on this configuration, so the default catalog omits it.

## Maintaining the feed

The UTF-8 JSON document supports `version: 1` and a `games` array of up to 200 entries. The maximum feed size is 256 KiB. Each entry requires a nonempty `title` and an absolute HTTPS `url` for a single NRO of up to 256 MiB. Optional fields are `sha256`, `license`, `source` and `compatibility`. The built-in catalog provides all four for each entry.

To try a custom source without running a server, save this example as `my-games.json` and import it from Files or the Android system picker.

```json
{
  "version": 1,
  "games": [
    {
      "title": "My CPU smoke test",
      "url": "https://raw.githubusercontent.com/omarcosdecastro/Switch2Mobile/39cbf0c5ee7daba8e54f6149459219a68d15e2b6/examples/mobile-smoke/mobile-smoke.nro",
      "sha256": "ed9358b5509ca4ec7d6c064be71cbb449d4d32ad2ad36a16a199e7f2e905dc78"
    }
  ]
}
```

1. Choose a publisher's versioned release asset or a commit-pinned raw file. Record its source and license. Credit separately licensed components.
2. Record the SHA-256 of the complete file, including appended metadata. Distinguish verified gameplay from a successful download or launch.
3. From the repository root, check metadata and run the offline tests:

   ```sh
   python3 -I tools/mobile/check_catalog.py
   python3 -I tools/mobile/test_catalog.py
   ```

4. Verify all current publisher files before shipping a catalog change:

   ```sh
   python3 -I tools/mobile/check_catalog.py --downloads
   ```

The download check streams each file and discards it after checking its header, declared image size and digest.
