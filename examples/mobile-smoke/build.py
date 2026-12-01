# SPDX-License-Identifier: CC0-1.0
"""Build mobile-smoke.nro next to this file using only Python 3."""

from pathlib import Path
from struct import pack, pack_into


def build():
    page = 0x1000
    image = bytearray(3 * page)
    marker = b"SWITCH2MOBILE_GUEST_OK"

    pack_into("<I", image, 0, 0x14000020)  # b 0x80 (skip NRO header)
    image[8:16] = b"HOMEBREW"
    image[16:20] = b"NRO0"
    pack_into("<I", image, 0x18, len(image))
    for index in range(3):  # text, read-only data, writable data
        pack_into("<II", image, 0x20 + 8 * index, index * page, page)

    pack_into("<5I", image, 0x80,
              0x10007C00,                      # adr x0, 0x1000 (marker)
              0xD2800001 | (len(marker) << 5),  # mov x1, marker length
              0xD40004E1,                      # svc #0x27 (OutputDebugString)
              0xD40000E1,                      # svc #0x07 (ExitProcess)
              0x14000000)                      # b . (await host shutdown)
    image[page:page + len(marker)] = marker
    # Android's library reads a title and program ID from the optional NACP asset.
    nacp = bytearray(0x4000)
    title = b"Switch2Mobile CPU Smoke"
    nacp[:len(title)] = title
    pack_into("<I", nacp, 0x302C, 1)  # American English
    nacp[0x3060:0x3063] = b"1.0"
    pack_into("<Q", nacp, 0x3078, 0x0532534D4F4B4500)  # sample-only ID
    assets = pack("<4sI6Q", b"ASET", 0, 0, 0, 0x38, len(nacp), 0, 0)
    return image + assets + nacp


if __name__ == "__main__":
    Path(__file__).with_name("mobile-smoke.nro").write_bytes(build())
