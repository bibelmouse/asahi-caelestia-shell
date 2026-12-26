#!/usr/bin/env python3
"""Temporarily mute output sinks while the laptop lid is closed."""

import fcntl
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile


def pactl(*args):
    return subprocess.check_output(("/usr/bin/pactl", *args), text=True, timeout=3)


def save_state(path, names):
    if not names:
        path.unlink(missing_ok=True)
        return
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as pending:
        temporary = Path(pending.name)
        try:
            json.dump(sorted(names), pending)
            pending.flush()
            temporary.replace(path)
        finally:
            temporary.unlink(missing_ok=True)


def sync_outputs(path, mute):
    saved = set(json.loads(path.read_text())) if path.is_file() else set()
    if not mute and not saved:
        return

    outputs = {sink["name"]: sink["mute"] for sink in json.loads(pactl("--format=json", "list", "sinks"))}
    if mute:
        unmuted = {name for name, muted in outputs.items() if not muted}
        if unmuted - saved:
            save_state(path, saved | unmuted)
        for name in sorted(unmuted):
            pactl("set-sink-mute", name, "1")
    else:
        for name in sorted(saved & outputs.keys()):
            if outputs[name]:
                pactl("set-sink-mute", name, "0")
            saved.remove(name)
            save_state(path, saved)


def main():
    if len(sys.argv) != 2 or sys.argv[1] not in ("mute", "restore"):
        raise SystemExit("Usage: lid-audio.py mute|restore")
    state = Path(os.environ["XDG_STATE_HOME"]) / "caelestia"
    state.mkdir(parents=True, exist_ok=True)
    path = state / "lid-muted-sinks.json"
    runtime = Path(os.environ["XDG_RUNTIME_DIR"])
    with (runtime / "asahi-caelestia-lid-audio.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        sync_outputs(path, sys.argv[1] == "mute")
        if path.is_file():
            print("pending")


if __name__ == "__main__":
    main()
