"""Read or change the internal display scale of the Asahi desktop profile."""

import fcntl
import json
import math
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time


SCALES = ("1.6", "1.6666667", "2")
SHARED = Path("/var/lib/asahi-caelestia-greeter/display")


def monitor():
    outputs = json.loads(subprocess.check_output(["hyprctl", "-j", "monitors"], text=True, timeout=3))
    for output in outputs:
        if output["name"] == "@PANEL@":
            return output
    raise RuntimeError("The internal Retina display is unavailable.")


def apply(output, scale):
    position = f'{int(output["x"])}x{int(output["y"])}'
    rule = f'hl.monitor({{ output = "@PANEL@", mode = "preferred", position = "{position}", scale = {scale} }})'
    subprocess.run(["hyprctl", "eval", rule], stdout=subprocess.DEVNULL, check=True, timeout=3)
    for _ in range(10):
        if math.isclose(monitor()["scale"], float(scale), abs_tol=0.005):
            return
        time.sleep(0.1)
    raise RuntimeError("Hyprland did not apply the requested scale.")


def main(args):
    config = Path(os.environ["XDG_CONFIG_HOME"]).resolve()
    if config.name != "config" or not config.parent.name.startswith("desktop.") or config.stat().st_uid != os.getuid():
        raise RuntimeError("Expected the active project desktop profile.")
    if args and (len(args) != 1 or args[0] not in SCALES):
        raise ValueError("Unsupported Retina scale.")
    local_state = config / "caelestia" / "retina-scale"
    active = (Path.home() / ".local/state/asahi-caelestia/current-desktop").resolve()
    share_scale = (
        config.parent == active and SHARED.is_dir() and not SHARED.is_symlink()
        and SHARED.stat().st_uid == os.getuid()
    )
    state = SHARED / "scale" if share_scale else local_state
    with local_state.with_suffix(".lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        output = monitor()
        if args:
            previous = float(output["scale"])
            requested = args[0]
            try:
                apply(output, requested)
                with tempfile.NamedTemporaryFile(mode="w", dir=state.parent, delete=False) as pending:
                    pending.write(requested + "\n")
                try:
                    if share_scale:
                        os.chmod(pending.name, 0o644)
                    os.replace(pending.name, state)
                finally:
                    Path(pending.name).unlink(missing_ok=True)
            except Exception:
                apply(output, previous)
                raise
            output = monitor()
        print(json.dumps({"scale": output["scale"], "width": output["width"], "height": output["height"]}))


if __name__ == "__main__":
    try:
        main(sys.argv[1:])
    except (OSError, KeyError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
        sys.exit(str(error))
