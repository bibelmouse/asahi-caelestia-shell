"""Read and update the real Apple SPI trackpad settings in the running session."""

import fcntl
import json
import math
import os
import subprocess
import sys

from caelestia.utils.paths import atomic_write, config_dir


DEFAULTS = {
    "sensitivity": 0.0,
    "scroll_factor": 0.3,
    "scroll_acceleration": False,
    "inertia": False,
    "tap_to_click": True,
    "tap_and_drag": True,
    "natural_scroll": True,
    "clickfinger_behavior": True,
    "disable_while_typing": True,
}
LIMITS = {"sensitivity": (-1, 1), "scroll_factor": (0.1, 2)}


def check_value(key, value):
    if key in LIMITS:
        low, high = LIMITS[key]
        if type(value) not in (int, float) or not math.isfinite(value) or not low <= value <= high:
            raise ValueError(f"{key} must be between {low} and {high}")
        return round(value, 2)
    if key not in DEFAULTS or type(value) is not bool:
        raise ValueError(f"Invalid trackpad setting: {key}")
    return value


def reload_hyprland():
    for args, required in ((["reload"], "ok"), (["configerrors"], "")):
        output = subprocess.check_output(["/usr/bin/hyprctl", *args], text=True, timeout=5).strip()
        if output != required:
            raise ValueError(output)


def read_settings(previous):
    settings = DEFAULTS.copy()
    for line in previous.splitlines():
        key, separator, value = line.partition("=")
        if separator and key in DEFAULTS:
            settings[key] = check_value(key, json.loads(value))
    return settings


def kinetic(enable):
    def control(*args):
        return subprocess.check_output(["/usr/bin/hyprctl", *args], text=True, timeout=6).strip()

    plugin = config_dir / "caelestia/hypr-kinetic-scroll.so"
    loaded = "Plugin hypr-kinetic-scroll " in control("plugin", "list")
    if loaded == enable:
        return
    if enable:
        if not plugin.is_file() or plugin.is_symlink() or plugin.stat().st_uid != os.getuid():
            raise ValueError("Install the reviewed native plugin first")
        version = json.loads(control("-j", "version"))
        if version.get("commit") != "11cbc6c577b84ffb1edf4df3fc5b6128c3ae6947":
            raise ValueError("Rebuild the plugin for this Hyprland revision")
    if control("plugin", "load" if enable else "unload", str(plugin)) != "ok":
        raise ValueError("Could not switch kinetic scrolling")


def main(args):
    if os.getuid() == 0 or len(args) > 1:
        raise ValueError("Run as the desktop user with an optional JSON object")
    path = config_dir / "caelestia/trackpad.conf"
    if path.is_symlink() or not path.parent.is_dir():
        raise ValueError("No project trackpad configuration directory")
    with path.with_suffix(".lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        previous = path.read_text() if path.exists() else None
        settings = read_settings(previous or "")
        if args == ["--restore"]:
            if settings["inertia"]:
                kinetic(True)
            return
        if args:
            if not os.environ.get("WAYLAND_DISPLAY") or not os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
                raise ValueError("No running Wayland session")
            changes = {key: check_value(key, value) for key, value in json.loads(args[0]).items()}
            if changes:
                settings.update(changes)
                atomic_write(path, "".join(f"{key}={json.dumps(value)}\n" for key, value in settings.items()))
                try:
                    reload_hyprland()
                    if "inertia" in changes:
                        kinetic(settings["inertia"])
                except (OSError, ValueError, subprocess.SubprocessError):
                    if previous is None:
                        path.unlink()
                    else:
                        atomic_write(path, previous)
                    reload_hyprland()
                    raise
        print(json.dumps(settings))


if __name__ == "__main__":
    try:
        main(sys.argv[1:])
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        sys.exit(str(error))
