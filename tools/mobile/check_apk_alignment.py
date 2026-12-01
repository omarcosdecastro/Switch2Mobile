#!/usr/bin/env python3
"""Check 16 KiB PT_LOAD and native library ZIP offsets in a mobile APK."""

import argparse
import struct
import sys
import zipfile
import zlib

PAGE = 16 * 1024
ELF = struct.Struct("<16sHHIQQQIHHHHHH")
PROGRAM = struct.Struct("<IIQQQQQQ")
MACHINES = {"arm64-v8a": 183, "x86_64": 62}
MAX_HEADER_BYTES = 1024 * 1024


def check_elf(stream, size, abi):
    header = stream.read(ELF.size)
    if len(header) != ELF.size:
        raise ValueError("truncated ELF header")
    ident, kind, machine, version, _, table, _, _, ehsize, stride, count, *_ = ELF.unpack(header)
    if (ident[:7] != b"\x7fELF\x02\x01\x01" or kind != 3 or machine != MACHINES[abi]
            or version != 1 or ehsize != ELF.size):
        raise ValueError(f"expected an ELF64 shared object for {abi}")
    end = table + count * stride
    if stride != PROGRAM.size or table < ELF.size or end > min(size, MAX_HEADER_BYTES):
        raise ValueError("invalid program table or headers exceed the 1 MiB inspection limit")
    stream.read(table - ELF.size)
    entries = stream.read(count * stride)
    if len(entries) != count * stride:
        raise ValueError("truncated program table")

    loads = 0
    for kind, _, offset, address, _, filesz, memsz, align in PROGRAM.iter_unpack(entries):
        if kind != 1:  # PT_LOAD
            continue
        if filesz > memsz or (filesz and offset + filesz > size):
            raise ValueError("PT_LOAD extends beyond the file or segment")
        if align < PAGE or (align & (align - 1)) or (offset - address) % align:
            raise ValueError(f"PT_LOAD offset={offset:#x} vaddr={address:#x} align={align:#x}")
        loads += 1
    if not loads:
        raise ValueError("missing PT_LOAD")
    return loads


def check_apk(path):
    with open(path, "rb") as raw, zipfile.ZipFile(raw) as archive:
        if "AndroidManifest.xml" not in archive.namelist():
            raise ValueError("missing AndroidManifest.xml")
        seen = set()
        for entry in archive.infolist():
            parts = entry.filename.split("/")
            if len(parts) != 3 or parts[0] != "lib" or not parts[2].endswith(".so"):
                continue
            if parts[1] not in MACHINES or entry.filename in seen:
                raise ValueError(f"{entry.filename}: unsupported ABI or duplicate entry")
            seen.add(entry.filename)
            try:
                if entry.compress_type == zipfile.ZIP_STORED:
                    # The local header owns the padding. Central-directory extras can differ.
                    raw.seek(entry.header_offset + 26)
                    name_len, extra_len = struct.unpack("<HH", raw.read(4))
                    offset = entry.header_offset + 30 + name_len + extra_len
                    if offset % PAGE:
                        raise ValueError(f"stored ZIP data starts at {offset:#x}")
                    packaging = f"stored at {offset:#x}"
                elif entry.compress_type == zipfile.ZIP_DEFLATED:
                    packaging = "deflated"
                else:
                    raise ValueError(f"unsupported ZIP compression {entry.compress_type}")
                with archive.open(entry) as stream:
                    loads = check_elf(stream, entry.file_size, parts[1])
            except (ValueError, struct.error, zipfile.BadZipFile, EOFError, zlib.error) as error:
                raise ValueError(f"{entry.filename}: {error}") from error
            print(f"{entry.filename}: {loads} aligned PT_LOAD, {packaging}")
        if not seen:
            raise ValueError("no native libraries under lib/<abi>/")
        print(f"PASS: checked {len(seen)} native libraries")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apk", help="path to a locally built APK")
    args = parser.parse_args()
    try:
        check_apk(args.apk)
    except (OSError, ValueError, zipfile.BadZipFile, RuntimeError, EOFError) as error:
        print(f"FAIL: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
