#!/usr/bin/python
"""Use the Nexus language in desktop activation and application launch."""

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile


path = Path(__file__).resolve().parent
profile = path.parent.parent
locales = {"en_US": "en_US.UTF-8", "ru_RU": "ru_RU.UTF-8"}


def current_language():
    settings = json.loads((path / "shell.json").read_text())
    return settings.get("general", {}).get("language", "")


def environment(language):
    russian = language == "ru_RU" or not language and os.environ.get("LANG", "").startswith("ru")
    locale = locales["ru_RU" if russian else "en_US"]
    return {
        "LANG": locale,
        "LC_ALL": "",
        "LC_MESSAGES": locale,
        "LANGUAGE": "ru:en" if russian else "en",
        "LOCPATH": "/usr/lib/locale",
    }


def main(args):
    action, *options = args
    settings = environment(options[0] if action == "publish" and options else current_language())
    if action == "run":
        os.environ.update(settings)
        if Path(options[0]).name == "google-chrome":
            chrome_language = "ru" if settings["LANGUAGE"].startswith("ru") else "en-US"
            options.insert(1, "--lang=" + chrome_language)
        if Path(options[0]).name == "caelestia-photos":
            for key, directory in (("XDG_CONFIG_HOME", "config"), ("XDG_CACHE_HOME", "cache"),
                                   ("XDG_STATE_HOME", "state")):
                os.environ[key] = str(profile / directory)
        if Path(options[0]).name.lower() == "thunar":
            os.environ["GTK_USE_PORTAL"] = "1"
            module = Path.home() / ".local/lib/caelestia-media/thunar-swipe.so"
            if module.is_file():
                options.insert(1, f"--gtk-module={module}")
        if (path / "app_display.py").is_file():
            from app_display import configure
            configure(options, os.environ)
        os.execvpe(options[0], options, os.environ)
    if action == "publish":
        values = [f"{key}={value}" for key, value in settings.items()]
        calls = "\n".join(f"hl.env({json.dumps(key)}, {json.dumps(value)})" for key, value in settings.items())
        with tempfile.NamedTemporaryFile(mode="w", dir=path, delete=False) as handle:
            temporary = Path(handle.name)
            try:
                handle.write(calls + "\n")
                handle.flush()
                temporary.replace(path / "desktop-locale.lua")
            finally:
                temporary.unlink(missing_ok=True)
        subprocess.run(["/usr/bin/dbus-update-activation-environment", "--systemd", *values], check=True, timeout=6)
        if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
            subprocess.run(["/usr/bin/hyprctl", "eval", calls], check=True, timeout=6)
        return
    raise SystemExit("Expected run or publish")


if __name__ == "__main__":
    main(sys.argv[1:])
