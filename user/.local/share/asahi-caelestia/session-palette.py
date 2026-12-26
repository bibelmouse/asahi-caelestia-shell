"""Publish only validated colours for the greeter and boot theme."""

import json
import os
from pathlib import Path
import re
import sys
import tempfile


COLOURS = {
    "background": "131317",
    "surfaceContainer": "201b32",
    "surfaceContainerHigh": "403652",
    "onSurface": "f4efff",
    "onSurfaceVariant": "ddd5f3",
    "primary": "c2c1ff",
    "onPrimary": "272145",
    "outline": "998bbb",
    "error": "ffb9cf",
    "tertiary": "f5b2e0",
}
SHARED = Path("/var/lib/asahi-caelestia-greeter/display")


def read_palette(scheme):
    values = scheme["colours"]
    palette = {}
    for role, fallback in COLOURS.items():
        value = values.get(role, fallback)
        if not isinstance(value, str) or re.fullmatch(r"[a-fA-F0-9]{6}", value) is None:
            raise ValueError(f"Invalid Caelestia colour for {role}")
        palette[role] = value.lower()
    return palette


def published_scheme(scheme):
    colours = {}
    for role, value in scheme["colours"].items():
        if re.fullmatch(r"[a-zA-Z0-9_]{1,48}", role) and isinstance(value, str) and re.fullmatch(r"[a-fA-F0-9]{6}", value):
            colours[role] = value.lower()
    return {
        "name": "caelestia",
        "flavour": "shared",
        "mode": "light" if scheme.get("mode") == "light" else "dark",
        "colours": colours,
    }


def published_region(settings):
    general = settings.get("general", {})
    services = settings.get("services", {})
    language = general.get("language")
    clock = services.get("clockFormat")
    units = services.get("weatherUnits")
    city = str(services.get("weatherLocation", "")).strip()
    coordinates = []
    if re.fullmatch(r"[+-]?\d+(?:\.\d+)?,\s*[+-]?\d+(?:\.\d+)?", city):
        lat, lon = map(float, city.split(","))
        if abs(lat) <= 90 and abs(lon) <= 180:
            coordinates = [round(lat, 2), round(lon, 2)]
    return {
        "language": language if language in ("en_US", "ru_RU") else "",
        "clock": clock if clock in ("TwelveHour", "TwentyFourHour") else "Auto",
        "weather": units if units in ("Celsius", "Fahrenheit", "Kelvin") else "Auto",
        "coordinates": coordinates,
    }


def replace_if_changed(destination, contents, mode):
    if destination.is_symlink():
        raise ValueError(f"Unsafe palette output path: {destination}")
    if destination.exists() and destination.read_text(encoding="utf-8") == contents:
        return
    with tempfile.NamedTemporaryFile(
        mode="w", encoding="utf-8", dir=destination.parent, delete=False
    ) as temporary:
        pending = Path(temporary.name)
    try:
        pending.write_text(contents, encoding="utf-8")
        pending.chmod(mode)
        pending.replace(destination)
    finally:
        pending.unlink(missing_ok=True)


def main():
    if os.getuid() == 0:
        raise ValueError("Run as the desktop user")
    profile = (Path.home() / ".local/state/asahi-caelestia/current-desktop").resolve(strict=True)
    scheme = json.loads((profile / "state/caelestia/scheme.json").read_text(encoding="utf-8"))
    colours = read_palette(scheme)
    if SHARED.is_dir() and not SHARED.is_symlink() and SHARED.stat().st_uid == os.getuid():
        settings = json.loads((profile / "config/caelestia/shell.json").read_text(encoding="utf-8"))
        replace_if_changed(SHARED / "region.json", json.dumps(published_region(settings)) + "\n", 0o644)
        public = json.dumps(colours, sort_keys=True, separators=(",", ":")) + "\n"
        replace_if_changed(SHARED / "palette.json", public, 0o644)
        shared_scheme = json.dumps(published_scheme(scheme), sort_keys=True, separators=(",", ":")) + "\n"
        replace_if_changed(SHARED / "lock-scheme.json", shared_scheme, 0o644)


if __name__ == "__main__":
    try:
        main()
    except (OSError, KeyError, ValueError) as error:
        sys.exit(str(error))
