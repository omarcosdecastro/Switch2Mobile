#!/usr/bin/env python3
"""Exercise the curated catalog, its limits and the NRO verification checks."""

import hashlib
import io
import json
import runpy
import unittest
import zipfile
from pathlib import Path

CHECK = runpy.run_path(str(Path(__file__).with_name("check_catalog.py")))
CATALOG = CHECK["CATALOG"]
read_games = CHECK["read_games"]
check_nro = CHECK["check_nro"]
verify_download = CHECK["verify_download"]


def feed(games, version=1):
    return io.BytesIO(json.dumps({"version": version, "games": games}).encode())


class CatalogTests(unittest.TestCase):
    game = {"title": "Sample", "url": "https://example.org/game.nro"}

    def test_published_entries_are_pinned_and_credited(self):
        with CATALOG.open("rb") as stream:
            games = read_games(stream)
        self.assertGreaterEqual(len(games), 3)
        self.assertEqual(len({game["url"] for game in games}), len(games))
        self.assertEqual(len({game["title"].casefold() for game in games}), len(games))
        self.assertEqual(len({game["sha256"].lower() for game in games}), len(games))
        for game in games:
            for field in ("license", "source", "compatibility", "sha256", "size"):
                self.assertTrue(game[field])
        smoke, = (g for g in games if g["title"] == "Switch2Mobile CPU Smoke")
        sample = CATALOG.parent.parent / "examples/mobile-smoke/mobile-smoke.nro"
        with sample.open("rb") as stream:
            self.assertEqual(check_nro(stream, smoke["sha256"])[0], smoke["size"])

    def test_catalog_revision_and_download_size(self):
        game = dict(self.game, size=128)
        with_revision = {"version": 1, "revision": 1, "games": [game]}
        self.assertEqual(read_games(io.BytesIO(json.dumps(with_revision).encode())), [game])
        for revision in (True, -1, 2**63, "1"):
            with self.subTest(revision=revision), self.assertRaises(ValueError):
                read_games(io.BytesIO(json.dumps(dict(with_revision, revision=revision)).encode()))

    def test_valid_boundaries(self):
        self.assertEqual(read_games(feed([])), [])
        self.assertEqual(len(read_games(feed([self.game] * 200))), 200)
        data = feed([self.game]).getvalue().ljust(256 * 1024)
        self.assertEqual(read_games(io.BytesIO(data)), [self.game])

    def test_invalid_feed(self):
        for data in (b"", b"{", b"[]", b"\xff", b" " * (256 * 1024 + 1),
                     feed([], True).read(), feed([], 1.0).read(), feed([], 2).read(),
                     feed({}).read(), feed([self.game] * 201).read()):
            with self.subTest(size=len(data)), self.assertRaises(ValueError):
                read_games(io.BytesIO(data))

    def test_invalid_entry(self):
        for fields in ({"title": " "}, {"url": "x.nro"}, {"url": "http://example.org"},
                       {"url": "https://u@example.org"}, {"url": "https://host:bad"},
                       {"source": 1}, {"source": "file:///tmp/info"}, {"sha256": "a" * 63},
                       {"sha256": None}, {"license": []}, {"compatibility": ""},
                       {"size": True}, {"size": 127}, {"size": 256 * 1024 * 1024 + 1}):
            with self.subTest(fields=fields), self.assertRaises(ValueError):
                read_games(feed([dict(self.game, **fields)]))

    def test_archive_entry_schema(self):
        game = dict(self.game, sha256="a" * 64, archive_sha256="b" * 64,
                    archive_entry="switch/demo.nro", size=128)
        data = {"version": 1, "games": [], "archives": [game]}
        self.assertEqual(read_games(io.BytesIO(json.dumps(data).encode())), [game])
        for member in ("", "/demo.nro", "..\\demo.nro", "x/../demo.nro", "demo.exe"):
            with self.subTest(member=member), self.assertRaises(ValueError):
                read_games(io.BytesIO(json.dumps(dict(data, archives=[dict(game, archive_entry=member)])).encode()))
        with self.assertRaises(ValueError):
            read_games(io.BytesIO(json.dumps(dict(data, games=[self.game] * 200)).encode()))

    def test_archive_download_verifies_both_hashes_and_exact_member(self):
        nro = bytearray(128)
        nro[16:20] = b"NRO0"
        nro[24:28] = len(nro).to_bytes(4, "little")
        zipped = io.BytesIO()
        member = "switch/demo.nro"
        with zipfile.ZipFile(zipped, "w") as archive:
            archive.writestr(member, nro)
            archive.writestr("other.nro", b"not a game")
        payload = zipped.getvalue()
        game = dict(self.game, sha256=hashlib.sha256(nro).hexdigest(),
                    archive_sha256=hashlib.sha256(payload).hexdigest(), archive_entry=member)
        self.assertEqual(verify_download(io.BytesIO(payload), game)[0], len(payload))
        for changes in ({"archive_sha256": "a" * 64}, {"sha256": "b" * 64},
                        {"archive_entry": "missing.nro"}, {"archive_entry": "other.nro"}):
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                verify_download(io.BytesIO(payload), dict(game, **changes))

    def test_nro_integrity(self):
        blob = bytearray(130)
        blob[16:20] = b"NRO0"
        blob[24:28] = (128).to_bytes(4, "little")
        digest = hashlib.sha256(blob).hexdigest()
        self.assertEqual(check_nro(io.BytesIO(blob), digest.upper(), 130), (130, digest))
        for bad, expected, limit in [(b"", None, 130), (blob[:20], None, 130),
                                     (bytes(130), None, 130), (blob, "0" * 64, 130),
                                     (blob, None, 129)]:
            with self.subTest(size=len(bad), limit=limit), self.assertRaises(ValueError):
                check_nro(io.BytesIO(bad), expected, limit)
        blob[24:28] = (131).to_bytes(4, "little")
        with self.assertRaises(ValueError):
            check_nro(io.BytesIO(blob), None)


if __name__ == "__main__":
    unittest.main()
