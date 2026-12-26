#!/usr/bin/python
"""Use the native Caelestia wallpaper and colour pipeline through one serialized entry point."""

import fcntl
import json
import os
import random
import subprocess
import sys
import tempfile
import time
import uuid
from pathlib import Path

from PIL import Image

from caelestia.utils import paths, scheme, wallpaper
from caelestia.utils.theme import apply_colours

from theme_palettes import import_palette, installed_palettes, online_catalog, online_palette, palette_files


state_file = paths.c_state_dir / "appearance-presets.json"
catalog = paths.c_config_dir / "schemes"
selection_keys = ("name", "flavour", "mode", "variant")
apply_errors = (OSError, ValueError, RuntimeError, subprocess.SubprocessError, Image.DecompressionBombError)


def load_state():
    if not state_file.exists():
        return {"presets": [], "mode": "off", "minutes": 30, "nextAt": 0, "last": ""}
    return json.loads(state_file.read_text())


def update_due(state):
    state["nextAt"] = int(time.time() * 1000) + state["minutes"] * 60_000


def selected_theme():
    selection = scheme.get_scheme()
    return {key: getattr(selection, key) for key in selection_keys}


def valid_image(value):
    image = Path(value).expanduser().resolve()
    if not wallpaper.is_valid_image(image):
        raise ValueError(f"Wallpaper unavailable: {image.name}")
    with Image.open(image) as data:
        data.verify()
    return image


def apply_preset(preset):
    image = valid_image(preset["wallpaper"])
    old = scheme.get_scheme()
    target = scheme.Scheme({**preset["theme"], "colours": old.colours})
    if target.name != "dynamic":
        if target.mode not in scheme.get_scheme_modes(target.name, target.flavour):
            raise ValueError("The saved colour scheme is unavailable.")
        target._update_colours()
    old_wallpaper = wallpaper.get_wallpaper()
    touched = (paths.scheme_path, paths.wallpaper_path_path,
               paths.wallpaper_link_path, paths.wallpaper_thumbnail_path)
    original = {
        p: (os.readlink(p), True) if p.is_symlink() else (p.read_bytes(), False) if p.is_file() else None
        for p in touched
    }

    scheme.scheme = target
    try:
        # Passing the complete selection to the normal wallpaper workflow keeps
        # its palette updates, templates and post-hook in the same operation.
        wallpaper.set_wallpaper(image, no_smart=True)
    except apply_errors:
        scheme.scheme = old
        for file, value in original.items():
            if value is None:
                file.unlink(missing_ok=True)
            elif value[1]:
                file.unlink(missing_ok=True)
                file.symlink_to(value[0])
            else:
                with tempfile.NamedTemporaryFile(dir=file.parent, delete=False) as copy:
                    copy.write(value[0])
                    temporary = Path(copy.name)
                temporary.replace(file)
        if old_wallpaper or original[paths.scheme_path]:
            apply_colours(old.colours, old.mode)
        raise


def find_preset(state, preset_id):
    for preset in state["presets"]:
        if preset["id"] == preset_id:
            return preset
    raise ValueError("The preset no longer exists.")


def set_preset(state, preset):
    apply_preset(preset)
    state["last"] = preset["id"]
    update_due(state)


def apply_palette(name, flavour, mode=None):
    old = scheme.get_scheme()
    supported = scheme.get_scheme_modes(name, flavour)
    if not supported:
        raise ValueError("The colour scheme is unavailable.")
    selected_mode = mode or (old.mode if old.mode in supported else next(iter(supported)))
    target = scheme.Scheme({**selected_theme(), "name": name, "flavour": flavour,
                            "mode": selected_mode, "colours": old.colours})
    try:
        target.update_colours()
        apply_colours(target.colours, target.mode)
    except apply_errors:
        old.save()
        apply_colours(old.colours, old.mode)
        raise
    scheme.scheme = target


def remove_palette(state, name, flavour):
    folder, files = palette_files(catalog, name, flavour)
    if any((p["theme"]["name"], p["theme"]["flavour"]) == (name, flavour) for p in state["presets"]):
        raise ValueError("This palette is used by a saved preset.")
    old = scheme.get_scheme()
    if (old.name, old.flavour) == (name, flavour):
        apply_palette("caelestia", "default")
    # Rename the whole variant out of the catalogue in one operation.
    with tempfile.TemporaryDirectory(dir=catalog.parent) as temp:
        detached = Path(temp) / "removed"
        folder.rename(detached)
        for file in files:
            (detached / file.name).unlink()


def advance(state):
    if state["mode"] == "off" or state["nextAt"] > time.time() * 1000:
        return ""
    update_due(state)
    # Keep one future deadline even if media or a scheme was deleted.
    paths.atomic_dump(state_file, state)
    presets = state["presets"]
    position = next((i for i, p in enumerate(presets) if p["id"] == state["last"]), -1)
    candidates = presets[position + 1:] + presets[:position + 1]
    if state["mode"] == "random":
        previous = [p for p in candidates if p["id"] == state["last"]]
        candidates = [p for p in candidates if p["id"] != state["last"]]
        random.shuffle(candidates)
        candidates.extend(previous)
    for preset in candidates:
        try:
            set_preset(state, preset)
            return ""
        except apply_errors as error:
            print(f"Could not rotate to preset {preset['id']}: {error}", file=sys.stderr)
            continue
    return "No saved preset with available files could be applied."


def run(action, args, state):
    if action == "status":
        return {"installed": installed_palettes(catalog)}
    if action == "save":
        name, image = args
        name = name.strip()
        if not name or len(name) > 60:
            raise ValueError("Enter a preset name of 1–60 characters.")
        if any(p["name"].casefold() == name.casefold() for p in state["presets"]):
            raise ValueError("A preset with that name already exists.")
        if len(state["presets"]) >= 100:
            raise ValueError("The list already contains 100 presets.")
        image = str(valid_image(image))
        state["presets"].append({
            "id": uuid.uuid4().hex,
            "name": name,
            "wallpaper": image,
            "theme": selected_theme(),
        })
    elif action == "apply":
        set_preset(state, find_preset(state, args[0]))
    elif action == "remove":
        state["presets"].remove(find_preset(state, args[0]))
        if state["last"] == args[0]:
            state["last"] = ""
        if not state["presets"]:
            state["mode"] = "off"
    elif action == "schedule":
        mode, minutes = args[0], int(args[1])
        if mode not in ("off", "queue", "random") or not 1 <= minutes <= 1440:
            raise ValueError("Choose an interval from 1 to 1440 minutes.")
        if mode != "off" and not state["presets"]:
            raise ValueError("Save a preset before enabling rotation.")
        state.update(mode=mode, minutes=minutes)
        update_due(state)
    elif action == "tick":
        return {"error": advance(state)}
    elif action == "library":
        choices, cached = online_catalog()
        return {"library": choices, "cached": cached}
    elif action in ("import", "import-online"):
        filename = Path(args[0])
        data = online_palette(args[0]) if action == "import-online" else None
        name, flavour, mode = import_palette(catalog, filename, data=data)
        result = {"imported": f"{name}/{flavour}", "installed": installed_palettes(catalog)}
        if action == "import-online":
            try:
                apply_palette(name, flavour, mode)
            except apply_errors:
                result["error"] = "Could not apply the downloaded palette."
        return result
    elif action == "apply-palette":
        apply_palette(*args)
    elif action == "delete-palette":
        remove_palette(state, *args)
        return {"removed": True, "installed": installed_palettes(catalog)}
    else:
        raise ValueError("Unknown appearance command.")
    return {}


def main():
    if sys.argv[1:] == ["wait-tick"]:
        # A screen-off or locked compositor need not advance Qt's animation clock.
        # Sleep outside the shared lock so editing presets and schedules remains immediate.
        while True:
            schedule = load_state()
            if schedule["mode"] == "off" or not schedule["presets"]:
                return
            remaining = schedule["nextAt"] / 1000 - time.time()
            if remaining <= 0:
                result = subprocess.run(["/usr/bin/timeout", "--kill-after=3s", "45s",
                                         sys.executable, __file__, "tick"], capture_output=True, text=True)
                if result.stderr:
                    print(result.stderr, file=sys.stderr, end="", flush=True)
                lines = result.stdout.splitlines()
                print(lines[-1] if result.returncode == 0 and lines else "{}", flush=True)
                time.sleep(1)
            else:
                time.sleep(min(remaining, 2))

    os.umask(0o077)
    scheme.scheme_data_dir = catalog
    state_file.parent.mkdir(parents=True, exist_ok=True)
    with state_file.with_suffix(".lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        state = load_state()
        action, *args = sys.argv[1:]
        try:
            result = run(action, args, state)
            if action in ("save", "apply", "remove", "schedule", "tick"):
                paths.atomic_dump(state_file, state)
        except apply_errors as error:
            result = {"error": str(error)}
        print(json.dumps({"state": state, **result}))


if __name__ == "__main__":
    main()
