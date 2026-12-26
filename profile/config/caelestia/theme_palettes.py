"""Import colour data in the native Caelestia or Tinted Theming Base16 format."""

import json
import re
import urllib.request
from pathlib import Path

from caelestia.utils import paths, scheme


revision = "6f92e2d42f1ecff784a7a7b2e1dc9da00a97b8b6"
index_url = f"https://api.github.com/repos/tinted-theming/schemes/git/trees/{revision}?recursive=1"
palette_url = f"https://raw.githubusercontent.com/tinted-theming/schemes/{revision}/base16"
cache = paths.c_cache_dir / "base16-library" / revision / "index.json"
slug_pattern = re.compile(r"[a-z0-9][a-z0-9._-]{0,95}")
hex_pattern = re.compile(r"#?([0-9a-f]{6})", re.IGNORECASE)
native_required = {"background", "onBackground", "surface", "onSurface", "primary", "onPrimary"}
base16_keys = {f"base{i:02X}" for i in range(16)}
base16_line = re.compile(
    r"""[ \t]*(base0[0-9A-Fa-f])[ \t]*:[ \t]*(["']?)#?([0-9A-Fa-f]{6})\2[ \t]*(?:#.*)?"""
)


def fetch(url, limit):
    request = urllib.request.Request(url, headers={"User-Agent": "Asahi-Caelestia-Nexus"})
    with urllib.request.urlopen(request, timeout=8) as response:
        body = response.read(limit + 1)
    if len(body) > limit:
        raise ValueError("The catalogue response is too large.")
    return body.decode("utf-8-sig")


def online_catalog():
    try:
        tree = json.loads(fetch(index_url, 1_000_000))
        if tree.get("truncated"):
            raise ValueError("The Base16 index is incomplete.")
        files = sorted({
            match.group(1) for item in tree["tree"]
            if item.get("type") == "blob"
            and (match := re.fullmatch(r"base16/([a-z0-9][a-z0-9._-]{0,95})\.yaml", item["path"]))
        })
        if not files:
            raise ValueError("The Base16 index contains no palettes.")
        paths.atomic_dump(cache, {"items": files})
        return files, False
    except (OSError, ValueError, KeyError) as error:
        if cache.is_file():
            return json.loads(cache.read_text())["items"], True
        raise ValueError("The online Base16 library is unavailable.") from error


def online_palette(name):
    if not slug_pattern.fullmatch(name):
        raise ValueError("Invalid Base16 palette identifier.")
    try:
        return fetch(f"{palette_url}/{name}.yaml", 32_768)
    except OSError as error:
        raise ValueError("The Base16 palette could not be downloaded.") from error


def luminance(value):
    def linear(channel):
        return channel / 12.92 if channel <= 0.04045 else ((channel + 0.055) / 1.055) ** 2.4

    return sum(weight * linear(int(value[i:i + 2], 16) / 255)
               for i, weight in zip((0, 2, 4), (0.2126, 0.7152, 0.0722)))


def mix(first, second, ratio):
    return "".join(f"{round(int(first[i:i + 2], 16) * (1 - ratio) + int(second[i:i + 2], 16) * ratio):02X}"
                   for i in (0, 2, 4))


def mode_for(background, foreground):
    return "dark" if luminance(background) < luminance(foreground) else "light"


def default_colours(mode):
    return scheme.read_colours_from_file(paths.scheme_data_dir / "caelestia" / "default" / f"{mode}.txt")


def native_palette(data, filename):
    colours = {}
    for line in data.splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        fields = line.split()
        if len(fields) != 2 or not (value := hex_pattern.fullmatch(fields[1])):
            raise ValueError("Expected one Caelestia colour role and a six-digit RGB value per line.")
        key = fields[0]
        if key in colours:
            raise ValueError(f"Duplicate Caelestia colour role: {key}")
        colours[key] = value.group(1).upper()
    if missing := native_required - colours.keys():
        raise ValueError("Missing Caelestia roles: " + ", ".join(sorted(missing)))
    mode = filename.stem.lower()
    if mode not in ("light", "dark"):
        mode = mode_for(colours["background"], colours["onBackground"])
    result = default_colours(mode)
    if extra := colours.keys() - (default_colours("light").keys() | default_colours("dark").keys()):
        raise ValueError("Unknown Caelestia roles: " + ", ".join(sorted(extra)))
    result.update(colours)
    return result, mode


def readable_on(background):
    return "FFFFFF" if luminance(background) < 0.179 else "000000"


def base16_palette(data):
    palette = {}
    variant = ""
    for line in data.splitlines():
        if line.startswith("variant:"):
            variant = line.partition(":")[2].strip().strip("\"'")
        if match := base16_line.fullmatch(line):
            key = "base" + match.group(1)[4:].upper()
            if key in palette:
                raise ValueError(f"Duplicate Base16 colour: {key}")
            palette[key] = match.group(3).upper()
    if palette.keys() != base16_keys:
        raise ValueError("Base16 requires one RGB colour each for base00 through base0F.")
    b = palette
    bg, fg = b["base00"], b["base05"]
    mode = variant if variant in ("dark", "light") else mode_for(bg, fg)
    roles = default_colours(mode)
    roles.update(
        background=bg, onBackground=fg, surface=bg, onSurface=fg,
        surfaceDim=bg, surfaceBright=mix(bg, fg, .18), surfaceContainerLowest=bg,
        surfaceContainerLow=mix(bg, b["base01"], .65), surfaceContainer=b["base01"],
        surfaceContainerHigh=mix(b["base01"], b["base02"], .6), surfaceContainerHighest=b["base02"],
        surfaceVariant=b["base02"], onSurfaceVariant=b["base04"], outline=mix(b["base03"], fg, .45),
        outlineVariant=b["base03"], inverseSurface=fg, inverseOnSurface=bg,
        surfaceTint=b["base0D"], error=b["base08"], onError=readable_on(b["base08"]),
        errorContainer=mix(bg, b["base08"], .3), onErrorContainer=fg,
    )
    for role, base in (("primary", "base0D"), ("secondary", "base0E"), ("tertiary", "base0C")):
        colour = b[base]
        capital = role.capitalize()
        roles.update({
            role: colour, f"on{capital}": readable_on(colour),
            f"{role}Dim": mix(colour, bg, .12), f"{role}Container": mix(bg, colour, .30),
            f"on{capital}Container": fg, f"{role}Fixed": colour,
            f"{role}FixedDim": mix(colour, bg, .12),
            f"on{capital}Fixed": readable_on(colour), f"on{capital}FixedVariant": readable_on(colour),
        })
    roles["inversePrimary"] = mix(roles["primary"], bg, .35)
    ansi = (0, 8, 11, 10, 13, 14, 12, 5, 3, 8, 11, 10, 13, 14, 12, 7)
    roles.update({f"term{i}": b[f"base{value:02X}"] for i, value in enumerate(ansi)})
    return roles, mode


def import_palette(catalog, filename, data=None):
    online = data is not None
    if online:
        name = "base16"
        flavour = filename.name
        colours, mode = base16_palette(data)
    else:
        name = "imported"
        flavour = re.sub(r"[^a-z0-9_-]+", "-", filename.stem.lower()).strip("-_")[:64] or "palette"
        if not filename.is_file():
            raise ValueError("The selected palette file is unavailable.")
        with filename.open("rb") as source:
            data = source.read(32_769)
        if len(data) > 32_768:
            raise ValueError("Palette files are limited to 32 KiB.")
        data = data.decode("utf-8-sig")
        if filename.suffix.lower() == ".txt":
            colours, mode = native_palette(data, filename)
        elif filename.suffix.lower() in (".yaml", ".yml"):
            colours, mode = base16_palette(data)
        else:
            raise ValueError("Choose a Caelestia TXT or a Base16 YAML file.")

    text = "".join(f"{key} {value}\n" for key, value in colours.items())
    base = flavour
    number = 2
    while (path := catalog / name / flavour / f"{mode}.txt").is_file():
        if path.read_text() == text:
            return name, flavour, mode
        flavour = f"{base}-{number}"
        number += 1
    paths.atomic_write(path, text)
    return name, flavour, mode


def installed_palettes(catalog):
    rows = []
    for source in ("base16", "imported"):
        for folder in (catalog / source).glob("*"):
            times = [file.stat().st_mtime_ns for file in folder.glob("*.txt") if file.is_file()]
            if times:
                rows.append((min(times), source, folder.name))
    return [f"{source}/{flavour}" for _, source, flavour in sorted(rows, reverse=True)]


def palette_files(catalog, name, flavour):
    if name not in ("base16", "imported") or not slug_pattern.fullmatch(flavour):
        raise ValueError("Only imported palettes can be removed.")
    folder = catalog / name / flavour
    if folder.resolve() != catalog.resolve() / name / flavour or not folder.is_dir():
        raise ValueError("The installed palette is unavailable.")
    files = list(folder.iterdir())
    if not files or any(p.is_symlink() or not p.is_file() or p.name not in ("light.txt", "dark.txt") for p in files):
        raise ValueError("The palette folder contains unexpected files.")
    return folder, files
