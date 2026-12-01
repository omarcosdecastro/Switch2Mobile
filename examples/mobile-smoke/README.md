# Switch2Mobile guest smoke test

Open `mobile-smoke.nro` to check whether the emulator runs AArch64 guest code. The guest writes `SWITCH2MOBILE_GUEST_OK` to the emulator log once and calls `ExitProcess`. It draws no frames, plays no audio, and accepts no input. The screen can stay blank throughout the run.

## Run the sample

1. Copy [mobile-smoke.nro](./mobile-smoke.nro) to a folder accessible from the mobile app.
2. On iOS, choose **Open Homebrew** and select the file in Files. On Android, choose **Folder** in the library, grant access to the sample's folder, and open **Switch2Mobile CPU Smoke**.
3. Inspect the session's `log/eden_log.txt` with Info logging enabled. Look for `SWITCH2MOBILE_GUEST_OK` under `Debug.Emulated`, followed by `Process … exiting` under `Kernel.SVC`. Android exposes this log under **Settings > Share Debug Logs**. In the iOS Simulator's app data container, look under `Library/Application Support/log/`. See the [Simulator instructions](../../docs/build/iOS.mdx).

## Rebuild offline

From the repository root, run:

```sh
python3 -I examples/mobile-smoke/build.py
```

The Python 3 standard library is sufficient. The [source](./build.py) generates the NRO header, AArch64 guest program, data and library metadata. The generated file is 28,728 bytes. Its SHA-256 is `ed9358b5509ca4ec7d6c064be71cbb449d4d32ad2ad36a16a199e7f2e905dc78`.

## Reuse

The generator and generated NRO are original to this example and available under [CC0 1.0](../../LICENSES/CC0-1.0.txt). You can copy, modify and redistribute both, including in commercial projects. The sample uses no console keys, firmware, game assets or SDK libraries.
