# SPDX-License-Identifier: CC0-1.0
"""Build a sparse 4 GiB+ variant of the original guest smoke NRO."""

import argparse
from hashlib import sha256
from pathlib import Path
from struct import pack_into, unpack_from


SOURCE_SIZE = 28_728
SOURCE_SHA256 = "ed9358b5509ca4ec7d6c064be71cbb449d4d32ad2ad36a16a199e7f2e905dc78"
PREFIX_SHA256 = "5f327e86568b9d068b4b44acf267b9f3c8bdefb92ce82f95b2cfa893fe8d31c1"
NACP_SHA256 = "95ff84e4b737405da75c7bc26c787d0737f7539d72f23f3de9e79879f9a15386"
NACP_RELATIVE_OFFSET = 0x100001000


def build(output: Path):
    with Path(__file__).with_name("mobile-smoke.nro").open("rb") as stream:
        source = stream.read(SOURCE_SIZE + 1)
    if sha256(source).hexdigest() != SOURCE_SHA256:
        raise ValueError("The source NRO does not match the CC0 smoke fixture")

    program_size, = unpack_from("<I", source, 0x18)
    prefix = bytearray(source[:program_size + 0x38])
    pack_into("<Q", prefix, program_size + 0x18, NACP_RELATIVE_OFFSET)
    nacp = bytearray(source[len(prefix):])
    nacp[:0x200] = b"Switch2Mobile Large CPU Smoke".ljust(0x200, b"\0")
    pack_into("<Q", nacp, 0x3078, 0x0532534D4F4B4C00)
    nacp_offset = program_size + NACP_RELATIVE_OFFSET

    stream = output.open("x+b")
    try:
        with stream:
            stream.write(prefix)
            stream.seek(nacp_offset)
            stream.write(nacp)
            stream.seek(0)
            if sha256(stream.read(len(prefix))).hexdigest() != PREFIX_SHA256:
                raise ValueError("NRO header or program differs from the fixture")
            stream.seek(nacp_offset)
            if sha256(stream.read(len(nacp))).hexdigest() != NACP_SHA256:
                raise ValueError("NACP differs from the fixture")
        size = output.stat().st_size
        if size != nacp_offset + len(nacp):
            raise ValueError(f"Unexpected fixture size {size}")
    except (OSError, ValueError):
        output.unlink()
        raise

    print(f"{output}: {size} bytes; NACP at {nacp_offset:#x}; sha256 {NACP_SHA256}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="path to a new .nro on a sparse filesystem")
    args = parser.parse_args()
    try:
        build(args.output)
    except (OSError, ValueError) as exc:
        parser.exit(1, f"{exc}\n")
