#!/usr/bin/python
"""Run NetworkManager commands under the graphical session's usual policy."""

import json
import os
from pathlib import Path
import shlex
import subprocess
import sys
import tempfile
import time


def worker(request):
    with (request / "input").open() as source:
        args, secret = json.load(source)
    (request / "input").unlink()
    try:
        result = subprocess.run(
            ["/usr/bin/nmcli", *args], input=secret, text=True,
            capture_output=True, timeout=38,
            env={**os.environ, "LC_ALL": "C.UTF-8"},
        )
        output = [result.returncode, result.stdout, result.stderr]
    except subprocess.TimeoutExpired:
        output = [1, "", "NetworkManager did not respond in time."]
    if secret:
        password = secret.rstrip("\n")
        for i in (1, 2):
            output[i] = output[i].replace(password, "[hidden]") if password else output[i]
    partial = request / "output.tmp"
    partial.write_text(json.dumps(output))
    partial.replace(request / "output")


def main(args):
    if args[0] == "--worker":
        worker(Path(args[1]))
        return 0

    secret = sys.stdin.readline() if args[0] == "--ask" else ""
    with tempfile.TemporaryDirectory(prefix="caelestia-nm-", dir=os.environ["XDG_RUNTIME_DIR"]) as directory:
        request = Path(directory)
        (request / "input").write_text(json.dumps([args, secret]))
        worker_command = shlex.join([sys.executable, __file__, "--worker", directory])
        code = f"hl.dsp.exec_cmd({json.dumps(worker_command, ensure_ascii=False)})"
        subprocess.run(["/usr/bin/hyprctl", "dispatch", code], check=True, capture_output=True, timeout=4)
        deadline = time.monotonic() + 42
        while time.monotonic() < deadline:
            response = request / "output"
            if response.exists():
                status, output, error = json.loads(response.read_text())
                sys.stdout.write(output)
                sys.stderr.write(error)
                return status
            time.sleep(.04)
    print("The graphical session could not reach NetworkManager.", file=sys.stderr)
    return 1


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
