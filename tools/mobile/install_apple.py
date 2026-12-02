#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later

"""Install a Switch2Mobile Apple preview using Xcode's device tools."""

import argparse
from contextlib import contextmanager
from pathlib import Path, PurePosixPath
import plistlib
import re
import shutil
import stat
import subprocess
import sys
import tempfile
import zipfile


@contextmanager
def open_app(package):
    if package.is_dir() and package.suffix == ".app":
        yield package
        return
    if package.suffix != ".zip":
        raise ValueError("Choose the preview ZIP or an Apple .app bundle.")

    with zipfile.ZipFile(package) as archive, tempfile.TemporaryDirectory() as temporary:
        target = Path(temporary)
        roots = set()
        seen = set()
        entries = archive.infolist()
        for entry in entries:
            name = PurePosixPath(entry.filename)
            key = str(name).casefold()
            if (
                not name.parts
                or name.is_absolute()
                or ".." in name.parts
                or "\\" in entry.filename
                or key in seen
                or stat.S_ISLNK(entry.external_attr >> 16)
            ):
                raise ValueError("The archive contains an unsafe or duplicate path.")
            roots.add(name.parts[0])
            seen.add(key)

        if len(roots) != 1 or not next(iter(roots)).endswith(".app"):
            raise ValueError("The archive must contain a single .app bundle.")
        if sum(entry.file_size for entry in entries) > shutil.disk_usage(target).free:
            raise ValueError("There is not enough storage to open the preview ZIP.")
        for entry in entries:
            path = Path(archive.extract(entry, target))
            if not entry.is_dir() and (entry.external_attr >> 16) & stat.S_IXUSR:
                path.chmod(0o755)
        yield target / next(iter(roots))


def bundle_id(app, physical):
    with (app / "Info.plist").open("rb") as source:
        info = plistlib.load(source)
    expected = "iPhoneOS" if physical else "iPhoneSimulator"
    platforms = info.get("CFBundleSupportedPlatforms")
    if not isinstance(platforms, list) or expected not in platforms:
        label = "iPhone or iPad" if physical else "Simulator"
        raise ValueError(f"Use the package built for {label}.")
    identifier = info.get("CFBundleIdentifier", "")
    if not isinstance(identifier, str) or not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9.-]*", identifier):
        raise ValueError("Could not read the Switch2Mobile bundle identifier.")
    if physical and not (app / "embedded.mobileprovision").is_file():
        raise ValueError("Use a development-signed .app with provisioning for your device.")
    return identifier


def run(*command):
    subprocess.run(command, check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("package", type=Path, metavar="ZIP_OR_APP")
    target = parser.add_mutually_exclusive_group()
    target.add_argument("--simulator", metavar="NAME_OR_UDID", default="booted")
    target.add_argument("--device", metavar="NAME_OR_UDID", help="a paired iPhone or iPad")
    args = parser.parse_args()

    try:
        with open_app(args.package.resolve()) as app:
            identifier = bundle_id(app, physical=args.device is not None)
            run("codesign", "--verify", "--strict", str(app))
            if args.device:
                run("xcrun", "devicectl", "device", "install", "app", "--device", args.device,
                    "--timeout", "60", str(app))
                run("xcrun", "devicectl", "device", "process", "launch", "--device", args.device,
                    "--timeout", "30", identifier)
            else:
                run("xcrun", "simctl", "install", args.simulator, str(app))
                run("xcrun", "simctl", "launch", args.simulator, identifier)
    except (OSError, ValueError, zipfile.BadZipFile, plistlib.InvalidFileException,
            subprocess.CalledProcessError) as error:
        print(f"Could not install or open Switch2Mobile: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
