#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Render platform icons from the shared Switch2Mobile artwork."""

from pathlib import Path
from shutil import copyfile, which
from subprocess import run
from tempfile import TemporaryDirectory
from xml.etree import ElementTree

from PIL import Image, ImageOps


ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "assets/mobile"
DIST = ROOT / "dist"
ANDROID = ROOT / "src/android/app/src/main/res"
LANCZOS = Image.Resampling.LANCZOS


def glyph(symbol, size, width, monochrome=False):
    layer = Image.new("RGBA", (size, size))
    fitted = ImageOps.contain(symbol, (width, width), LANCZOS)
    if monochrome:
        mask = fitted.getchannel("A")
        fitted = Image.new("RGBA", fitted.size, "white")
        fitted.putalpha(mask)
    layer.alpha_composite(fitted, ((size - fitted.width) // 2, (size - fitted.height) // 2))
    return layer


def render_android(master, foreground, symbol):
    foreground.resize((432, 432), LANCZOS).save(ANDROID / "drawable/ic_launcher_foreground.png")
    glyph(symbol, 512, 406).save(ANDROID / "drawable/ic_yuzu.png")
    glyph(symbol, 288, 172).save(ANDROID / "drawable/ic_yuzu_splash.png")
    densities = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}
    for name, scale in densities.items():
        size = int(48 * scale)
        master.resize((size, size), LANCZOS).save(ANDROID / f"mipmap-{name}/ic_launcher.png")
        if name in ("hdpi", "xhdpi", "xxhdpi"):
            size = int(24 * scale)
            glyph(symbol, size, round(size * 0.92), monochrome=True).save(
                ANDROID / f"drawable-{name}/ic_stat_notification_logo.png"
            )
    with Image.open(ART / "switch2mobile.jpg") as banner:
        ImageOps.fit(banner, (320, 180), method=LANCZOS, centering=(0, 0.5)).save(
            ANDROID / "drawable-xhdpi/tv_banner.png"
        )


def render_desktop(master):
    master.resize((512, 512), LANCZOS).save(DIST / "Eglantine.png")
    desktop = master.convert("RGBA")
    desktop.resize((256, 256), LANCZOS).save(DIST / "eden.bmp")
    sizes = (16, 20, 24, 32, 40, 48, 64, 96, 128, 256)
    desktop.save(DIST / "eden.ico", sizes=[(s, s) for s in sizes])
    desktop.resize((256, 256), LANCZOS).save(DIST / "qt_themes/default/icons/256x256/eden.png")
    ns = "http://www.w3.org/2000/svg"
    ElementTree.register_namespace("", ns)
    svg = ElementTree.parse(ART / "brand-mark.svg")
    svg.getroot().attrib.update(width="1024", height="1024", viewBox="-22 -30 172 172")
    svg.getroot().insert(1, ElementTree.Element(f"{{{ns}}}rect", {
        "x": "-22", "y": "-30", "width": "172", "height": "172", "fill": "#10242A"
    }))
    svg.write(DIST / "dev.eden_emu.eden.svg", encoding="utf-8")
    copyfile(ART / "brand-mark.svg", DIST / "eglantine.icon/Assets/mark.svg")


def render_apple():
    if which("xcrun") is None:
        print("To refresh the macOS .icns and Assets.car, run this command on macOS with Xcode.")
        return
    with TemporaryDirectory() as directory:
        out = Path(directory)
        run([
            "xcrun", "actool", "--compile", directory, "--platform", "macosx",
            "--minimum-deployment-target", "13.0", "--target-device", "mac",
            "--app-icon", "eglantine", "--output-partial-info-plist", str(out / "Info.plist"),
            str(DIST / "eglantine.icon")
        ], check=True)
        copyfile(out / "Assets.car", DIST / "Assets.car")
        for name in ("eden.icns", "eglantine.icns"):
            copyfile(out / "eglantine.icns", DIST / name)


def main():
    with Image.open(ART / "app-icon.png") as master, Image.open(ART / "icon-foreground.png") as fg:
        render_android(master, fg, fg.crop(fg.getbbox()))
        render_desktop(master)
        avatar = master.resize((256, 256), LANCZOS)
        avatar.save(DIST / "eden_profile.jpg", quality=91, subsampling=0, optimize=True)
        copyfile(DIST / "eden_profile.jpg", ANDROID / "drawable/default_icon.jpg")
    render_apple()
    run(["python3", "-I", str(ROOT / "tools/update_profile_avatar.py")], check=True)


if __name__ == "__main__":
    main()
