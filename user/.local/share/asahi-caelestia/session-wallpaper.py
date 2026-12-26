"""Publish the selected wallpaper and a small login avatar on J293."""

import os
from pathlib import Path
import stat
import tempfile

from PIL import Image, ImageOps


DISPLAY = Path("/var/lib/asahi-caelestia-greeter/display")
def panel_size():
    for path in Path("/sys/class/drm").glob("card*-@PANEL@/modes"):
        try:
            w,h = map(int, path.read_text().splitlines()[0].split("x"))
            if 0 < w <= 8192 and 0 < h <= 8192:
                return w,h
        except (ValueError, OSError, IndexError):
            continue
    return (1920,1200)

SIZE = panel_size()


def snapshot(path):
    with Image.open(path) as image:
        if image.width * image.height > 64_000_000:
            raise ValueError("Wallpaper is too large")
        image = ImageOps.exif_transpose(image)
        fitted = ImageOps.fit(image.convert("RGB"), SIZE, Image.Resampling.LANCZOS)
        fitted.info.clear()
        return fitted


def publish(image, directory):
    for name, mode in (("wallpaper.rgb", 0o600), ("wallpaper.jpg", 0o644)):
        with tempfile.NamedTemporaryFile(dir=directory, delete=False) as out:
            pending = Path(out.name)
            try:
                if name.endswith(".jpg"):
                    image.save(out, format="JPEG", quality=94, subsampling=0)
                else:
                    out.write(image.tobytes())
                out.flush()
                os.fchmod(out.fileno(), mode)
                pending.replace(directory / name)
            finally:
                pending.unlink(missing_ok=True)


def publish_avatar(source, directory):
    dest = directory / "avatar.png"
    try:
        if not stat.S_ISREG(source.stat().st_mode):
            raise ValueError("No avatar")
        with Image.open(source) as image:
            if image.width * image.height > 64_000_000:
                raise ValueError("Avatar is too large")
            avatar = ImageOps.exif_transpose(image).convert("RGBA")
            avatar.thumbnail((640, 640), Image.Resampling.LANCZOS)
            avatar.info.clear()
    except (OSError, ValueError, Image.DecompressionBombError):
        dest.unlink(missing_ok=True)
        return
    with tempfile.NamedTemporaryFile(dir=directory, delete=False) as out:
        pending = Path(out.name)
        try:
            avatar.save(out, format="PNG")
            out.flush()
            os.fchmod(out.fileno(), 0o644)
            pending.replace(dest)
        finally:
            pending.unlink(missing_ok=True)


def main():
    if not os.getuid() or DISPLAY.is_symlink() or DISPLAY.stat().st_uid != os.getuid():
        raise SystemExit("Expected the desktop user's shared display directory")
    publish_avatar(Path.home() / ".face", DISPLAY)
    profile = (Path.home() / ".local/state/asahi-caelestia/current-desktop").resolve(strict=True)
    selected = profile / "state/caelestia/wallpaper/path.txt"
    try:
        source = Path(selected.read_text().strip())
        if not source.is_absolute() or not stat.S_ISREG(source.stat().st_mode):
            raise ValueError("No current wallpaper")
        image = snapshot(source)
    except (OSError, ValueError, Image.DecompressionBombError):
        image = snapshot(Path("/etc/xdg/quickshell/caelestia/assets/wallpaper.webp"))
    publish(image, DISPLAY)


if __name__ == "__main__":
    main()
