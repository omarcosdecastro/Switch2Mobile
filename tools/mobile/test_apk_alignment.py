#!/usr/bin/env python3
"""Exercise the command with small, generated ZIP and ELF fixtures."""

import struct
import subprocess
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

SCRIPT = Path(__file__).with_name("check_apk_alignment.py")
LIBRARY = "lib/arm64-v8a/libfixture.so"


def fixture_elf(align=16384, machine=183, offset=0, table=64, kind=1, filesz=100):
    header = struct.pack("<16sHHIQQQIHHHHHH", b"\x7fELF\x02\x01\x01",
                         3, machine, 1, 0, table, 0, 0, 64, 56, 1, 0, 0, 0)
    segment = struct.pack("<IIQQQQQQ", kind, 5, offset, 0, 0, filesz, 100, align)
    return header + segment


class AlignmentTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.apk = Path(directory.name) / "test.apk"

    def package(self, data, *, name=LIBRARY, stored=False, pad=False):
        with zipfile.ZipFile(self.apk, "w") as package:
            package.writestr("AndroidManifest.xml", b"fixture")
            entry = zipfile.ZipInfo(name)
            entry.compress_type = zipfile.ZIP_STORED if stored else zipfile.ZIP_DEFLATED
            if pad:
                extra_len = 16384 - (package.fp.tell() + 30 + len(name))
                entry.extra = struct.pack("<HH", 0xcafe, extra_len - 4) + bytes(extra_len - 4)
            package.writestr(entry, data)

    def verify(self, status, message):
        result = subprocess.run([sys.executable, "-I", str(SCRIPT), str(self.apk)],
                                capture_output=True, text=True, check=False)
        self.assertEqual(result.returncode, status, result.stdout + result.stderr)
        self.assertIn(message, result.stdout if status == 0 else result.stderr)

    def test_compressed(self):
        self.package(fixture_elf())
        self.verify(0, "1 aligned PT_LOAD, deflated")

    def test_zero_fill_segment(self):
        self.package(fixture_elf(offset=16384, filesz=0))
        self.verify(0, "1 aligned PT_LOAD")

    def test_stored(self):
        self.package(fixture_elf(machine=62), name="lib/x86_64/libfixture.so", stored=True, pad=True)
        self.verify(0, "stored at 0x4000")

    def test_bad_stored_offset(self):
        self.package(fixture_elf(), stored=True)
        self.verify(1, "stored ZIP data starts at")

    def test_bad_segments(self):
        for args, message in [({"align": 4096}, "align=0x1000"), ({"offset": 1}, "offset=0x1"),
                              ({"offset": 16384}, "beyond the file"), ({"kind": 2}, "missing PT_LOAD")]:
            with self.subTest(args=args):
                self.package(fixture_elf(**args))
                self.verify(1, message)

    def test_headers(self):
        oversized_table = 1024 * 1024
        header = fixture_elf(table=oversized_table)
        oversized = header[:64] + bytes(oversized_table - 64) + header[64:]
        for data, message in [(b"", "truncated ELF"), (bytes(64), "expected an ELF64"),
                              (fixture_elf(machine=62), "expected an ELF64"),
                              (oversized, "1 MiB inspection limit")]:
            with self.subTest(message=message):
                self.package(data)
                self.verify(1, message)

    def test_no_libraries(self):
        self.package(b"fixture", name="assets/file")
        self.verify(1, "no native libraries")

    def test_bad_second_library(self):
        self.package(fixture_elf())
        with zipfile.ZipFile(self.apk, "a") as package:
            package.writestr("lib/arm64-v8a/libsecond.so", fixture_elf(align=4096),
                             compress_type=zipfile.ZIP_DEFLATED)
        self.verify(1, "libsecond.so: PT_LOAD")

    def test_unreadable(self):
        self.verify(1, "FAIL")
        self.apk.write_bytes(b"")
        self.verify(1, "File is not a zip file")


if __name__ == "__main__":
    unittest.main()
