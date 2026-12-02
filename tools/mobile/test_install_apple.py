#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later

import plistlib
import runpy
import shutil
import stat
import tempfile
import unittest
import zipfile
from datetime import datetime, timedelta, timezone
from pathlib import Path
from unittest.mock import patch

INSTALLER = runpy.run_path(str(Path(__file__).with_name("install_apple.py")))
open_app = INSTALLER["open_app"]
bundle_id = INSTALLER["bundle_id"]
development_entitlements = INSTALLER["development_entitlements"]


class AppleInstallTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.package = Path(temporary.name) / "Switch2Mobile.zip"

    def write_package(self, *entries):
        with zipfile.ZipFile(self.package, "w") as archive:
            for name, data in entries:
                archive.writestr(name, data)

    def preview_info(self, platform):
        return plistlib.dumps({
            "CFBundleIdentifier": "io.github.omarcosdecastro.eglantine",
            "CFBundleSupportedPlatforms": [platform],
        })

    def test_simulator_bundle_keeps_its_executable(self):
        executable = zipfile.ZipInfo("Switch2Mobile.app/Switch2Mobile")
        executable.create_system = 3
        executable.external_attr = (stat.S_IFREG | 0o755) << 16
        self.write_package(
            ("Switch2Mobile.app/Info.plist", self.preview_info("iPhoneSimulator")),
            (executable, b"executable"),
        )
        with open_app(self.package) as app:
            self.assertEqual(bundle_id(app, physical=False), "io.github.omarcosdecastro.eglantine")
            self.assertTrue((app / "Switch2Mobile").stat().st_mode & stat.S_IXUSR)
            with self.assertRaisesRegex(ValueError, "package built for iPhone or iPad"):
                bundle_id(app, physical=True)
        self.assertFalse(app.exists())

    def test_device_build_requires_provisioning(self):
        self.write_package(("Switch2Mobile.app/Info.plist", self.preview_info("iPhoneOS")))
        with open_app(self.package) as app:
            with self.assertRaisesRegex(ValueError, "development-signed"):
                bundle_id(app, physical=True)

    def test_profile_matches_the_exact_app(self):
        identifier = "io.github.omarcosdecastro.eglantine"
        profile = {
            "ExpirationDate": datetime.now(timezone.utc) + timedelta(days=1),
            "TeamIdentifier": ["EXAMPLETEAM"],
            "ProvisionedDevices": ["example-device"],
            "Entitlements": {
                "application-identifier": "EXAMPLETEAM." + identifier,
                "get-task-allow": True,
            },
        }
        self.assertEqual(development_entitlements(profile, identifier), {
            "application-identifier": "EXAMPLETEAM." + identifier,
            "com.apple.developer.team-identifier": "EXAMPLETEAM",
            "get-task-allow": True,
        })
        with self.assertRaisesRegex(ValueError, "exact bundle identifier"):
            development_entitlements(profile, "io.example.other")
        with self.assertRaisesRegex(ValueError, "has expired"):
            development_entitlements(
                {**profile, "ExpirationDate": datetime(2000, 1, 1)}, identifier
            )
        with self.assertRaisesRegex(ValueError, "registered test devices"):
            development_entitlements({**profile, "ProvisionedDevices": []}, identifier)

    def test_unsafe_zip_paths(self):
        link = zipfile.ZipInfo("Switch2Mobile.app/Link")
        link.create_system = 3
        link.external_attr = (stat.S_IFLNK | 0o777) << 16
        for entries in (
            (("Switch2Mobile.app/../../escaped.txt", b"escaped"),),
            ((link, b"../outside"),),
            (("Switch2Mobile.app/Info.plist", b"a"), ("Switch2Mobile.app/info.plist", b"b")),
        ):
            with self.subTest(entries=entries):
                self.write_package(*entries)
                with self.assertRaisesRegex(ValueError, "unsafe or duplicate path"):
                    with open_app(self.package):
                        self.fail("Archive extracted before validating the paths")

    def test_empty_and_oversized_archives(self):
        self.package.touch()
        with self.assertRaises(zipfile.BadZipFile):
            with open_app(self.package):
                self.fail("Empty archive extracted")
        self.write_package(("Switch2Mobile.app/Info.plist", b"1234"))
        with patch.object(shutil, "disk_usage") as disk_usage:
            disk_usage.return_value.free = 3
            with self.assertRaisesRegex(ValueError, "not enough storage"):
                with open_app(self.package):
                    self.fail("Archive extracted before checking space")


if __name__ == "__main__":
    unittest.main()
