#!/usr/bin/env python3
"""Check a local mobile catalog and optionally verify its published NRO files."""

import argparse
import hashlib
import json
import re
import sys
import tempfile
import zipfile
from pathlib import Path
from urllib.parse import urlsplit
from urllib.request import HTTPRedirectHandler, build_opener

CATALOG = Path(__file__).resolve().parents[2] / "library" / "catalog.json"
MAX_FEED = 256 * 1024
MAX_GAMES = 200
MAX_FILE = 256 * 1024 * 1024
MAX_ARCHIVE = 64 * 1024 * 1024


def https_url(value):
    if not isinstance(value, str) or not value.isascii() or not value.isprintable():
        raise ValueError("expected an absolute HTTPS URL")
    url = urlsplit(value)
    if (url.scheme != "https" or not url.hostname or url.username is not None
            or " " in value or "\\" in value or url.fragment):
        raise ValueError("expected an absolute HTTPS URL without credentials or fragment")
    # Accessing port also validates its range and syntax.
    _ = url.port
    return value


class HTTPSRedirect(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return super().redirect_request(req, fp, code, msg, headers, https_url(newurl))


def read_games(stream):
    raw = stream.read(MAX_FEED + 1)
    if len(raw) > MAX_FEED:
        raise ValueError("feed exceeds 256 KiB")
    feed = json.loads(raw.decode("utf-8"))
    if (not isinstance(feed, dict) or type(feed.get("version")) is not int
            or feed["version"] != 1):
        raise ValueError("expected catalog version 1")
    if "revision" in feed and (type(feed["revision"]) is not int or not 0 <= feed["revision"] <= 2**63 - 1):
        raise ValueError("expected a nonnegative catalog revision")
    games = feed.get("games")
    archives = feed.get("archives", [])
    if not isinstance(games, list) or not isinstance(archives, list) or len(games) + len(archives) > MAX_GAMES:
        raise ValueError("expected a list of up to 200 games")
    for index, game in enumerate(games + archives):
        try:
            if not isinstance(game, dict):
                raise ValueError("expected an object")
            for key in ["title", "license", "compatibility"]:
                if key == "title" or key in game:
                    if not isinstance(game.get(key), str) or not game[key].strip():
                        raise ValueError(f"expected a nonempty {key}")
            https_url(game.get("url"))
            if "source" in game:
                https_url(game["source"])
            if "sha256" in game:
                check_hash_field(game["sha256"])
            archive = index >= len(games)
            if archive:
                check_hash_field(game.get("sha256"))
                check_hash_field(game.get("archive_sha256"))
                member = game.get("archive_entry")
                if (not isinstance(member, str) or len(member) > 512 or not member.lower().endswith(".nro")
                        or "\\" in member or re.search("[\\x00-\\x1f\\x7f-\\x9f]", member)
                        or any(part in ("", ".", "..") for part in member.split("/"))):
                    raise ValueError("invalid NRO archive entry")
            elif "archive_entry" in game or "archive_sha256" in game:
                raise ValueError("archive entries belong under archives")
            limit = MAX_ARCHIVE if archive else MAX_FILE
            if "size" in game and (type(game["size"]) is not int or not 0x80 <= game["size"] <= limit):
                raise ValueError("expected the download size in bytes")
        except ValueError as exc:
            raise ValueError(f"games[{index}]: {exc}") from exc
    return games + archives


def check_hash_field(value):
    if not isinstance(value, str) or not re.fullmatch("[a-fA-F0-9]{64}", value):
        raise ValueError("expected a 64-character hexadecimal SHA-256")


def check_nro(stream, expected_hash, limit=MAX_FILE):
    header = stream.read(0x80)
    if len(header) != 0x80 or header[16:20] != b"NRO0":
        raise ValueError("missing NRO0 header")
    digest = hashlib.sha256(header)
    size = len(header)
    while chunk := stream.read(64 * 1024):
        size += len(chunk)
        if size > limit:
            raise ValueError("NRO exceeds file size limit")
        digest.update(chunk)
    image_size = int.from_bytes(header[24:28], "little")
    if not 0x80 <= image_size <= size:
        raise ValueError("invalid declared NRO image size")
    checksum = digest.hexdigest()
    if expected_hash is not None and checksum != expected_hash.lower():
        raise ValueError("SHA-256 mismatch")
    return size, checksum


def verify_download(stream, game):
    if "archive_entry" not in game:
        size, digest = check_nro(stream, game.get("sha256"))
        return size, f"NRO0, {digest}"

    with tempfile.TemporaryFile() as staged:
        sha = hashlib.sha256()
        size = 0
        while chunk := stream.read(64 * 1024):
            size += len(chunk)
            if size > MAX_ARCHIVE:
                raise ValueError("archive exceeds 64 MiB")
            sha.update(chunk)
            staged.write(chunk)
        digest = sha.hexdigest()
        if digest != game["archive_sha256"].lower():
            raise ValueError("archive SHA-256 mismatch")
        staged.seek(0)
        with zipfile.ZipFile(staged) as archive:
            entries = archive.infolist()
            if len(entries) > 256:
                raise ValueError("archive contains too many entries")
            matches = [entry for entry in entries if entry.filename == game["archive_entry"]]
            if len(matches) != 1 or matches[0].is_dir() or not 128 <= matches[0].file_size <= MAX_FILE:
                raise ValueError("archive does not contain the expected NRO")
            member, = matches
            with archive.open(member) as nro:
                _, nro_digest = check_nro(nro, game["sha256"])
    return size, f"ZIP {digest}, NRO0 {nro_digest}"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("catalog", type=Path, nargs="?", default=CATALOG)
    parser.add_argument("--downloads", action="store_true",
                        help="also stream each NRO from its publisher and check its headers and hash")
    args = parser.parse_args()
    try:
        with args.catalog.open("rb") as stream:
            games = read_games(stream)
        print(f"Catalog version 1, {len(games)} entries")
        if args.downloads:
            opener = build_opener(HTTPSRedirect())
            for game in games:
                try:
                    with opener.open(game["url"], timeout=30) as stream:
                        size, verification = verify_download(stream, game)
                    if "size" in game and size != game["size"]:
                        raise ValueError(f"expected {game['size']} bytes, received {size}")
                except (OSError, ValueError, zipfile.BadZipFile, RuntimeError) as exc:
                    raise ValueError(f"{game['title']}: {exc}") from exc
                print(f"{game['title']}: {size} bytes, {verification}")
    except (OSError, ValueError, RecursionError) as exc:
        print(f"Catalog check failed: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
