"""Per-process scaling for desktop entries launched by Caelestia on J293."""

import json
import os
from pathlib import Path
import shutil
import subprocess


CONFIG = Path(__file__).with_name("app-display.json")
SYSTEM = {"thunar", "thunar-settings", "thunar-bulk-rename", "kitty", "kitten", "qs", "quickshell",
          "nexus", "python", "python3", "bash", "sh", "xdg-open", "gtk-launch", "gio"}
CHROMIUM = {"google-chrome", "google-chrome-stable", "chrome", "chromium", "chromium-browser",
            "brave-browser", "brave", "vivaldi", "microsoft-edge"}
ELECTRON = {"electron", "code", "code-oss", "codium", "discord", "slack", "obsidian"}


def read_settings():
    try:
        data = json.loads(CONFIG.read_text())
        if isinstance(data, dict):
            return data
    except (OSError, ValueError):
        pass
    return {}


def retina_ratio():
    # Wayland already includes the output scale in the application's DPR.
    try:
        outputs = json.loads(subprocess.check_output(
            ["/usr/bin/hyprctl", "-j", "monitors"], stderr=subprocess.DEVNULL, timeout=0.45))
        for output in outputs:
            if output["name"] == "@PANEL@":
                scale = float(output["scale"])
                if 1 <= scale <= 3:
                    return output["width"] / (1440 * scale)
    except (OSError, ValueError, TypeError, KeyError, subprocess.SubprocessError):
        pass
    return 1


def ratio(settings):
    mode = settings.get("mode", "macos")
    if mode == "macos":
        return retina_ratio()
    if mode == "custom":
        percent = settings.get("percent")
        if type(percent) in (float, int) and 75 <= percent <= 150:
            return percent / 100
    return 1


def toolkit(executable):
    name = Path(executable).name.lower()
    if name.startswith(("caelestia", "asahi-", "thunar", "kitty", "quickshell")) or name in SYSTEM:
        return None
    if name in CHROMIUM:
        return "chrome"
    if name in ELECTRON:
        return "electron"
    binary = shutil.which(executable)
    if not binary:
        return None
    try:
        binary = Path(binary).resolve(strict=True)
        if not binary.is_file() or binary.name.lower().startswith(("caelestia", "asahi-", "thunar", "kitty")):
            return None
        folder = binary.parent
        if (folder / "resources/app.asar").is_file() and (folder / "icudtl.dat").is_file():
            return "electron"
        # Inspect linkage without running an application or its dynamic loader.
        libs = subprocess.check_output(["/usr/bin/readelf", "-d", "--", str(binary)],
                                       stderr=subprocess.DEVNULL, timeout=0.35)
        if any(lib in libs for lib in (b"libQt6Gui", b"libQt6Quick", b"libQt6Widgets",
                                      b"libQt5Gui", b"libQt5Quick", b"libQt5Widgets")):
            for plugins in (folder / "platforms", folder / "plugins/platforms",
                            folder.parent / "lib/plugins/platforms", folder.parent / "plugins/platforms"):
                if (plugins / "libqwayland.so").is_file() or (plugins / "libqwayland-generic.so").is_file():
                    return "qt-bundle"
            return "qt"
        if b"libgtk-3" in libs or b"libgtk-4" in libs:
            return "gtk"
    except (OSError, RuntimeError, subprocess.SubprocessError):
        pass
    return None


def enable_feature(argv, extra, flag):
    name = flag.partition(":")[0]
    if any(name in arg for arg in argv if arg.startswith(("--enable-features=", "--disable-features="))):
        return
    for args in (argv, extra):
        for index, value in enumerate(args):
            if value.startswith("--enable-features="):
                args[index] += "," + flag
                return
    extra.append("--enable-features=" + flag)


def configure(argv, env):
    if not argv or not env.get("WAYLAND_DISPLAY"):
        return
    # A leading env assignment is common in desktop entries. Do not interpret
    # shell syntax or reorder explicit environment variables.
    if Path(argv[0]).name == "env":
        index = 1
        while index < len(argv) and "=" in argv[index] and not argv[index].startswith("-"):
            index += 1
        if index < len(argv) and not argv[index].startswith("-"):
            command = argv[index:]
            configure(command, env)
            argv[index:] = command
        return
    kind = toolkit(argv[0])
    if not kind:
        return
    prefs = read_settings()
    factor = ratio(prefs)
    adjust = abs(factor - 1) > 0.0005
    scale = f"{factor:.7f}"
    extra = []
    if kind in ("chrome", "electron"):
        if prefs.get("chromiumWayland", True) and not any(a.startswith("--ozone-platform") for a in argv):
            extra.append("--ozone-platform=wayland")
        if adjust and not any(a.startswith("--force-device-scale-factor") for a in argv):
            extra.append("--force-device-scale-factor=" + scale)
        if kind == "chrome" and prefs.get("smooth", True):
            if not any(a in ("--disable-smooth-scrolling", "--enable-smooth-scrolling") for a in argv):
                extra.append("--enable-smooth-scrolling")
            # Preserve the existing horizontal history gesture and field trials.
            enable_feature(argv, extra, "WaylandUnscaledTouchpadScrolling:scroll_scaling_factor/2.5")
    elif kind in ("qt", "qt-bundle"):
        if prefs.get("qtWayland", True) and not any(a.split("=")[0] in ("-platform", "--platform") for a in argv):
            env["QT_QPA_PLATFORM"] = "wayland;xcb"
            # Bundles such as Happ override QT_QPA_PLATFORM before constructing QApplication.
            if kind == "qt-bundle":
                extra.extend(("-platform", "wayland;xcb"))
        if adjust:
            env["QT_SCALE_FACTOR"] = scale
    elif kind == "gtk":
        if prefs.get("gtkWayland", True):
            env["GDK_BACKEND"] = "wayland,x11"
        if adjust:
            env["GDK_DPI_SCALE"] = scale
    argv[1:1] = extra
