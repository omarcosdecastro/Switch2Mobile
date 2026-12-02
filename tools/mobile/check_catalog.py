#!/usr/bin/env python3
"""Check a local mobile catalog and optionally verify its published NRO files."""

import argparse
import hashlib
import json
import re
import sys
from pathlib import Path
from urllib.parse import urlsplit
from urllib.request import HTTPRedirectHandler, build_opener

CATALOG = Path(__file__).resolve().parents[2] / "library" / "catalog.json"
MAX_FEED = 256 * 1024
MAX_GAMES = 200
MAX_FILE = 256 * 1024 * 1024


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
    if not isinstance(games, list) or len(games) > MAX_GAMES:
        raise ValueError("expected a list of up to 200 games")
    for index, game in enumerate(games):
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
            if "sha256" in game and (not isinstance(game["sha256"], str)
                                     or not re.fullmatch("[a-fA-F0-9]{64}", game["sha256"])):
                raise ValueError("expected a 64-character hexadecimal SHA-256")
            if "size" in game and (type(game["size"]) is not int or not 0x80 <= game["size"] <= MAX_FILE):
                raise ValueError("expected the download size in bytes")
        except ValueError as exc:
            raise ValueError(f"games[{index}]: {exc}") from exc
    return games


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
                        size, digest = check_nro(stream, game.get("sha256"))
                    if "size" in game and size != game["size"]:
                        raise ValueError(f"expected {game['size']} bytes, received {size}")
                except (OSError, ValueError) as exc:
                    raise ValueError(f"{game['title']}: {exc}") from exc
                print(f"{game['title']}: {size} bytes, NRO0, {digest}")
    except (OSError, ValueError, RecursionError) as exc:
        print(f"Catalog check failed: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
