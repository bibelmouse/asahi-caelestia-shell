"""Tint the installed Papirus folders using the current Caelestia colours."""

import errno
import hashlib
import re
import tempfile
from pathlib import Path


PAPIRUS = Path("/usr/share/icons/Papirus")
SIZES = (16, 22, 24, 32, 48, 64)
ICONS = (
    "folder", "folder-open", "folder-documents", "folder-download", "folder-music",
    "folder-pictures", "folder-videos", "folder-desktop", "folder-templates",
    "folder-publicshare", "user-home", "user-desktop",
)


def mix(first, second, weight):
    a = bytes.fromhex(first)
    b = bytes.fromhex(second)
    return bytes(round(x * (1 - weight) + y * weight) for x, y in zip(a, b)).hex()


def render_folder_icons(colours, parent):
    fallback = "Papirus-Dark" if colours.mode == "dark" else "Papirus-Light"
    if not (PAPIRUS / "48x48/places/folder.svg").is_file():
        return fallback

    roles = colours.colours
    tints = {
        "5294e2": mix(roles["primary"], roles["surface"], 0.18),
        "4877b1": mix(roles["primary"], roles["surface"], 0.39),
        "1d344f": roles["onPrimary"],
    }
    if not all(re.fullmatch(r"[a-fA-F0-9]{6}", colour) for colour in tints.values()):
        raise ValueError("Invalid folder icon palette")
    signature = hashlib.sha256((fallback + ":".join(tints.values())).encode()).hexdigest()[:12]
    name = f"Asahi-Caelestia-{signature}"
    target = parent / name
    if (target / "index.theme").is_file():
        return name

    parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".asahi-icons-", dir=parent) as temporary:
        candidate = Path(temporary) / name
        sections = []
        directories = []
        for size in SIZES:
            relative = f"{size}x{size}/places"
            source = PAPIRUS / relative
            destination = candidate / relative
            destination.mkdir(parents=True)
            for icon in ICONS:
                filename = icon + ".svg"
                if not (source / filename).is_file():
                    continue
                contents = (source / filename).read_text()
                for original, tint in tints.items():
                    contents = contents.replace("#" + original, "#" + tint)
                (destination / filename).write_text(contents)
            directories.append(relative)
            sections.append(f"[{relative}]\nSize={size}\nType=Fixed\nContext=Places\n")
        (candidate / "index.theme").write_text(
            f"[Icon Theme]\nName=Asahi Caelestia\nInherits={fallback}\nDirectories={','.join(directories)}\n\n"
            + "\n".join(sections)
        )
        try:
            candidate.rename(target)
        except OSError as error:
            if error.errno not in (errno.EEXIST, errno.ENOTEMPTY) or not (target / "index.theme").is_file():
                raise
    return name
