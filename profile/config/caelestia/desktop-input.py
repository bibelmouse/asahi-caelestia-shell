#!/usr/bin/python
"""List Hyprland shortcuts and manage the desktop's XKB and shortcut preferences."""

import ctypes
import fcntl
from functools import lru_cache
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile


config = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
directory = config / "caelestia"
settings_path = directory / "desktop-input.json"
lua_path = directory / "desktop-input.lua"
switch = "Next keyboard layout"
next_layout = 'hl.dsp.exec_cmd("/usr/bin/hyprctl switchxkblayout all next")'
actions = {
    "next-layout": (switch, next_layout),
    "file-manager": ("Open file manager", 'hl.dsp.exec_cmd("/usr/bin/qs -c caelestia ipc call defaultApps launch explorer")'),
    "browser": ("Open browser", 'hl.dsp.exec_cmd("/usr/bin/qs -c caelestia ipc call defaultApps launch browser")'),
    "editor": ("Open editor", 'hl.dsp.exec_cmd("/usr/bin/qs -c caelestia ipc call defaultApps launch editor")'),
    "terminal": ("Open terminal", 'hl.dsp.exec_cmd("/usr/bin/qs -c caelestia ipc call defaultApps launch terminal")'),
    "audio": ("Open audio app", 'hl.dsp.exec_cmd("/usr/bin/qs -c caelestia ipc call defaultApps launch audio")'),
    "playback": ("Open media player", 'hl.dsp.exec_cmd("/usr/bin/qs -c caelestia ipc call defaultApps launch playback")'),
    "maximize": ("Maximize or restore window", 'hl.dsp.window.fullscreen({ mode = "maximized" })'),
    "toggle-fullscreen": ("Toggle fullscreen", 'hl.dsp.window.fullscreen({ mode = "fullscreen" })'),
    "layout-float": ("Toggle floating window", 'hl.dsp.window.float({ action = "toggle" })'),
    "close": ("Close window", 'hl.dsp.window.close()'),
}
modifiers = {"SHIFT": 1, "CTRL": 4, "ALT": 8, "SUPER": 64}
right_modifiers = {"SHIFT_R": ("Shift_R", 1), "CONTROL_R": ("Control_R", 4),
                   "ALT_R": ("Alt_R", 8), "SUPER_R": ("Super_R", 64)}
modifier_mask = sum(modifiers.values())
layout_shortcut = "SUPER + space"
protected_keys = {"xf86poweroff", "caps_lock", "num_lock", "switch", "catchall"}
recovery_slots = {"65:q", "69:r", "76:r"}


def command(*args):
    return subprocess.check_output(args, timeout=6, text=True, stderr=subprocess.STDOUT).strip()


def read_hypr(option):
    return json.loads(command("/usr/bin/hyprctl", "-j", option))


def read_settings():
    if settings_path.is_file():
        return json.loads(settings_path.read_text())
    return {"layouts": ["us", "ru"], "bindings": []}


def keyboard_layouts():
    rows = Path("/usr/share/X11/xkb/rules/evdev.lst").read_text().splitlines()
    start = rows.index("! layout") + 1
    layouts = {}
    for row in rows[start:]:
        if row.startswith("!"):
            break
        if row.strip():
            key, label = row.strip().split(maxsplit=1)
            layouts[key] = label
    return layouts


def catalogue():
    result = dict(actions)
    for item in read_hypr("globalshortcuts"):
        name = item["name"]
        if re.fullmatch(r"caelestia:[A-Za-z0-9_]+", name):
            result[name] = (item.get("description") or name, f"hl.dsp.global({json.dumps(name)})")
    return result


@lru_cache(maxsize=1)
def xkb():
    lib = ctypes.CDLL("libxkbcommon.so.0")
    lib.xkb_keysym_from_name.argtypes = (ctypes.c_char_p, ctypes.c_int)
    lib.xkb_keysym_from_name.restype = ctypes.c_uint
    lib.xkb_keysym_get_name.argtypes = (ctypes.c_uint, ctypes.c_char_p, ctypes.c_size_t)
    lib.xkb_context_new.argtypes = (ctypes.c_int,)
    lib.xkb_context_new.restype = ctypes.c_void_p
    lib.xkb_context_unref.argtypes = (ctypes.c_void_p,)
    lib.xkb_keymap_new_from_names.argtypes = (ctypes.c_void_p, ctypes.c_void_p, ctypes.c_int)
    lib.xkb_keymap_new_from_names.restype = ctypes.c_void_p
    lib.xkb_keymap_unref.argtypes = (ctypes.c_void_p,)
    lib.xkb_keymap_key_get_syms_by_level.argtypes = (
        ctypes.c_void_p, ctypes.c_uint, ctypes.c_uint, ctypes.c_uint, ctypes.POINTER(ctypes.POINTER(ctypes.c_uint)))
    lib.xkb_keymap_num_levels_for_key.argtypes = (ctypes.c_void_p, ctypes.c_uint, ctypes.c_uint)
    lib.xkb_keymap_num_levels_for_key.restype = ctypes.c_uint
    lib.xkb_keysym_to_lower.argtypes = (ctypes.c_uint,)
    lib.xkb_keysym_to_lower.restype = ctypes.c_uint
    return lib


class RuleNames(ctypes.Structure):
    _fields_ = [(name, ctypes.c_char_p) for name in ("rules", "model", "layout", "variant", "options")]


@lru_cache(maxsize=128)
def physical_key(code, layouts):
    lib = xkb()
    context = lib.xkb_context_new(0)
    names = RuleNames(b"evdev", b"pc105", ",".join(layouts).encode(), b"", b"")
    keymap = lib.xkb_keymap_new_from_names(context, ctypes.byref(names), 0)
    try:
        if not keymap:
            return "", frozenset()
        symbols = set()
        name = ctypes.create_string_buffer(64)
        value = ctypes.POINTER(ctypes.c_uint)()
        for group in range(len(layouts)):
            for level in range(lib.xkb_keymap_num_levels_for_key(keymap, code, group)):
                count = lib.xkb_keymap_key_get_syms_by_level(keymap, code, group, level, ctypes.byref(value))
                if count > 0 and not name.value:
                    lib.xkb_keysym_get_name(value[0], name, len(name))
                symbols.update(lib.xkb_keysym_to_lower(value[i]) for i in range(count))
        return name.value.decode(), frozenset(symbols)
    finally:
        if keymap:
            lib.xkb_keymap_unref(keymap)
        lib.xkb_context_unref(context)


def keysym(key):
    return xkb().xkb_keysym_to_lower(xkb().xkb_keysym_from_name(key.encode(), 1))


def key_symbols(code, layouts):
    return physical_key(code, layouts)[1] | physical_key(code, ("us",))[1]


def check_key(key):
    if re.fullmatch(r"code:[1-9][0-9]{0,2}", key) and 8 <= int(key[5:]) <= 767:
        return key
    if not re.fullmatch(r"[A-Za-z0-9_]{1,45}", key) or not keysym(key):
        raise ValueError("invalid_key")
    return key


def key_parts(shortcut):
    *mods, key = [part.strip() for part in shortcut.split("+")]
    mods = list(dict.fromkeys(part.upper() for part in mods))
    if any(part not in modifiers and part not in right_modifiers for part in mods):
        raise ValueError("invalid_modifiers")
    bits = set(modifiers[part] if part in modifiers else right_modifiers[part][1] for part in mods)
    if key.upper() in right_modifiers:
        bits.add(right_modifiers[key.upper()][1])
    return sum(bits), check_key(key)


def same_key(first, second, layouts):
    if first.casefold() == second.casefold():
        return True
    if first.startswith("code:"):
        return not second.startswith("code:") and keysym(second) in key_symbols(int(first[5:]), layouts)
    if second.startswith("code:"):
        return keysym(first) in key_symbols(int(second[5:]), layouts)
    return bool(keysym(first) and keysym(first) == keysym(second))


def row_key(row):
    return row["key"] or ("code:" + str(row["keycode"]))


def slot(mask, key):
    return f"{mask}:{key.lower()}"


def row_slot(row):
    return slot(row["modmask"], row_key(row))


def chosen_shortcut(binds, settings, shortcut, excluded=""):
    mask, key = key_parts(shortcut)
    layouts = tuple(settings["layouts"])
    name = key
    if key.startswith("code:"):
        code = int(key[5:])
        name = physical_key(code, ("us",))[0] or physical_key(code, layouts)[0]
    if key == "code:472":
        name = "Fn"
    if not name or (not mask and not re.fullmatch(r"F[1-9][0-9]?|Fn|XF86\w+|Insert|Print|Pause|Menu", name)):
        raise ValueError("unsafe_key")
    if name.lower() in protected_keys or (mask == 12 and re.fullmatch(r"F(?:[1-9]|1[0-2])", name)):
        raise ValueError("unsafe_key")
    used = [(row["modmask"], row_key(row)) for row in binds
            if not row["submap"] and row_slot(row) != excluded]
    for original in settings.get("overrides", {}):
        if original != excluded:
            old_mask, old_key = original.split(":", 1)
            used.append((int(old_mask), old_key))
    if any(mask == used_mask and same_key(used_key, key, layouts) for used_mask, used_key in used):
        raise ValueError("already_bound")
    *parts, _ = [part.strip().upper() for part in shortcut.split("+")]
    canonical = [right_modifiers[part][0] if part in right_modifiers else part for part in parts]
    return " + ".join([*dict.fromkeys(canonical), right_modifiers.get(key.upper(), (key,))[0]])


def chosen_layout_labels(layouts):
    return [{"code": key, "label": value} for key, value in layouts.items()]


def upstream_labels():
    definitions = {}
    for path in (config / "hypr/variables.lua", directory / "hypr-vars.lua"):
        if not path.is_file():
            continue
        definitions.update(re.findall(r'^\s*kb(\w+)\s*=\s*(\{[^}]*\}|"[^"]*")', path.read_text(), re.MULTILINE))
    result = {}
    for action, literal in definitions.items():
        label = " ".join(re.findall(r"[A-Z][a-z]+|[A-Z]+(?=[A-Z]|$)|[0-9]+", action))
        for shortcut in re.findall(r'"([^"]+)"', literal):
            *mods, key = [part.strip().upper() for part in shortcut.split("+")]
            if all(part in modifiers for part in mods) and not (not mods and key in modifiers):
                result[sum(modifiers[part] for part in mods), key.lower()] = label
    return result


def binding_rows(live, settings):
    managed = {slot(*key_parts(row["shortcut"])): row for row in settings["bindings"]}
    overrides = {slot(*key_parts(chord)): original for original, chord in settings.get("overrides", {}).items()}
    custom = {slot(*key_parts(chord)): chord for chord in settings.get("overrides", {}).values()}
    custom.update({identity: row["shortcut"] for identity, row in managed.items()})
    counts = {}
    for row in live:
        identity = row_slot(row)
        counts[identity] = counts.get(identity, 0) + 1
    descriptions = upstream_labels()
    for row in live:
        key = row_key(row)
        mask = row["modmask"]
        labels = [label for label, bit in (("Super", 64), ("Ctrl", 4), ("Alt", 8), ("Shift", 1),
                                          ("Caps", 2), ("Mod2", 16), ("Mod3", 32), ("Mod5", 128)) if mask & bit]
        action = row["dispatcher"].removeprefix("HL.Dispatcher(").removesuffix(")")
        identity = row_slot(row)
        original = overrides.get(identity, identity)
        original_mask, original_key = original.split(":", 1)
        description = row["description"]
        if not description and action == "fullscreen" and original == "64:f":
            description = "Toggle fullscreen"
        elif not description and action == "fullscreen" and original == "72:f":
            description = "Maximize or restore window"
        caption = physical_key(row["keycode"], ("us",))[0] or key if row["keycode"] else key
        if identity in custom and not row["submap"]:
            *labels, trigger = custom[identity].split(" + ")
            labels = [part.title() if part in modifiers else part for part in labels]
            if trigger == "code:472":
                caption = "Fn"
        editable = (not row["submap"] and counts.get(identity) == 1 and not mask & ~modifier_mask
                    and not row["mouse"] and not row["catch_all"] and not row["non_consuming"]
                    and original not in recovery_slots and re.fullmatch(r"(?:code:\d+|[\w]+)", original_key)
                    and original_key not in protected_keys)
        yield {
            "shortcut": " + ".join([*labels, caption.upper() if len(caption) == 1 else caption]),
            "description": description or descriptions.get((int(original_mask), original_key))
            or ("Lua" if action.startswith("function:") else action),
            "submap": row["submap"], "id": identity, "editable": bool(editable),
            "changed": not row["submap"] and original != identity,
            "added": not row["submap"] and identity in managed,
        }


def render(settings, available):
    lines = ["-- asahi desktop input v3", "return {",
             f"    layouts = {json.dumps(','.join(settings['layouts']))},",
             "    overrides = {"]
    lines.extend(f"        [{json.dumps(key)}] = {json.dumps(chord)}," for key, chord in settings.get("overrides", {}).items())
    lines.extend(["    },", "    aliases = function(bind)",
                  f'        bind("{layout_shortcut}", "{switch}", {next_layout}, {{ locked = true, description = "{switch}" }})'])
    for row in settings["bindings"]:
        action = available.get(row["action"])
        if not action and re.fullmatch(r"caelestia:[A-Za-z0-9_]+", row["action"]):
            name = json.dumps(row["action"])
            action = (row["action"], f"hl.dsp.global({name})")
        if not action:
            continue
        label, dispatch = action
        flags = "{ description = " + json.dumps(label, ensure_ascii=False) + " }"
        lines.append(f'        bind({json.dumps(row["shortcut"])}, {json.dumps(row["action"])}, {dispatch}, {flags})')
    lines.extend(["    end", "}"])
    return "\n".join(lines) + "\n"


def write(path, content):
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as handle:
        temporary = Path(handle.name)
        try:
            handle.write(content)
            handle.flush()
            os.fsync(handle.fileno())
            temporary.replace(path)
        finally:
            temporary.unlink(missing_ok=True)


def apply(settings, available, expected, before):
    script = render(settings, available)
    previous = lua_path.read_text() if lua_path.exists() else None
    layouts_changed = settings["layouts"] != before["layouts"]
    with tempfile.TemporaryDirectory(dir=directory) as work:
        candidate = Path(work) / "bindings.lua"
        def register(contents):
            candidate.write_text(contents, encoding="utf-8")
            result = command("/usr/bin/hyprctl", "eval",
                             f'asahi_update_shortcuts({json.dumps(str(candidate))})')
            if result != "ok":
                raise ValueError("hyprland_error")

        try:
            if layouts_changed:
                write(lua_path, script)
                command("/usr/bin/hyprctl", "reload")
                if command("/usr/bin/hyprctl", "configerrors"):
                    raise ValueError("hyprland_error")
            else:
                register(script)
            live = read_hypr("binds")
            for identity, count in expected:
                if sum(not row["submap"] and row_slot(row) == identity for row in live) != count:
                    raise ValueError("hyprland_error")
            if not layouts_changed:
                write(lua_path, script)
            write(settings_path, json.dumps(settings, indent=2) + "\n")
        except (OSError, ValueError, subprocess.SubprocessError):
            if previous is None:
                lua_path.unlink(missing_ok=True)
            else:
                write(lua_path, previous)
            if layouts_changed:
                command("/usr/bin/hyprctl", "reload")
            else:
                register(render(before, available))
            raise
    return live


def main(args):
    directory.mkdir(parents=True, exist_ok=True)
    with (directory / ".desktop-input.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        operation, *params = args
        settings = read_settings()
        before = json.loads(json.dumps(settings))
        layouts = keyboard_layouts()
        available = catalogue()
        live = read_hypr("binds")
        aliases = settings["bindings"]
        overrides = settings.setdefault("overrides", {})
        expected = []
        if operation == "add-layout":
            code, = params
            if code not in layouts or code in settings["layouts"] or len(settings["layouts"]) >= 4:
                raise ValueError("invalid_layout")
            settings["layouts"].append(code)
        elif operation == "remove-layout":
            code, = params
            if code not in settings["layouts"] or len(settings["layouts"]) < 2:
                raise ValueError("invalid_layout")
            settings["layouts"].remove(code)
        elif operation == "bind":
            action, shortcut = params
            if action not in available:
                raise ValueError("unknown_action")
            chord = chosen_shortcut(live, settings, shortcut)
            aliases.append({"action": action, "shortcut": chord})
            expected.append((slot(*key_parts(chord)), 1))
        elif operation in ("edit", "reset", "unbind"):
            identity = params[0]
            user = next((row for row in aliases if slot(*key_parts(row["shortcut"])) == identity), None)
            if operation == "unbind" and user is None and identity.isdigit() and int(identity) < len(aliases):
                user = aliases[int(identity)]
                identity = slot(*key_parts(user["shortcut"]))
            current = next((row for row in binding_rows(live, settings) if not row["submap"] and row["id"] == identity), None)
            original = next((key for key, chord in overrides.items() if slot(*key_parts(chord)) == identity), identity)
            if not current:
                raise ValueError("unknown_binding")
            if operation == "unbind" and user:
                aliases.remove(user)
                expected.append((identity, 0))
            elif operation == "reset" and current["changed"]:
                del overrides[original]
                expected.extend([(identity, 0), (original, 1)])
            elif operation == "edit" and current["editable"]:
                if slot(*key_parts(params[1])) == identity:
                    return status(settings, layouts, live, available)
                chord = chosen_shortcut(live, settings, params[1], identity)
                if user:
                    user["shortcut"] = chord
                else:
                    overrides[original] = chord
                expected.extend([(identity, 0), (slot(*key_parts(chord)), 1)])
            else:
                raise ValueError("unknown_binding")
        elif operation == "reset-all":
            expected.extend((slot(*key_parts(chord)), 0) for chord in overrides.values())
            expected.extend((original, 1) for original in overrides)
            overrides.clear()
        elif operation not in ("get", "apply"):
            raise ValueError("invalid_action")
        if operation != "get":
            live = apply(settings, available, expected, before)
        return status(settings, layouts, live, available)


def status(settings, layouts, live, available):
    return {
        "settings": settings, "layouts": chosen_layout_labels(layouts), "binds": list(binding_rows(live, settings)),
        "actions": [{"id": name, "label": item[0]} for name, item in available.items()],
    }


if __name__ == "__main__":
    try:
        print(json.dumps(main(sys.argv[1:]), ensure_ascii=False))
    except (ValueError, KeyError, OSError, subprocess.SubprocessError) as error:
        print(json.dumps({"error": str(error)}))
