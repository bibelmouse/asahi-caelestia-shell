#!/usr/bin/python
"""Open a saved screenshot or the current clipboard PNG on explicit request."""

import os
from pathlib import Path
import subprocess
import sys
import tempfile
from urllib.parse import unquote, urlsplit


HERE = Path(__file__).resolve().parent
MEDIA = Path.home() / ".local/lib/caelestia-media/caelestia-photos"


def open_image(path):
    if not path.is_absolute() or path.suffix.lower() != ".png" or not path.is_file():
        raise ValueError("Invalid screenshot path")
    subprocess.run([sys.executable, HERE / "desktop-language.py", "run", MEDIA, path], check=True)


def open_capture(argument):
    if argument != "--clipboard":
        if argument.startswith("file:"):
            uri = urlsplit(argument)
            if uri.netloc:
                raise ValueError("Expected a local file")
            argument = unquote(uri.path)
        open_image(Path(argument))
        return
    # Do not keep a screenshot history on disk when the destination is clipboard.
    with tempfile.TemporaryDirectory(prefix="caelestia-image-", dir=os.environ["XDG_RUNTIME_DIR"]) as stage:
        image = Path(stage) / "Clipboard.png"
        with image.open("xb") as target:
            subprocess.run([HERE / "bin/wl-paste", "--no-newline", "--type", "image/png"],
                           stdout=target, timeout=4, check=True)
        with image.open("rb") as source:
            if source.read(8) != b"\x89PNG\r\n\x1a\n":
                raise ValueError("Missing PNG")
        open_image(image)


if __name__ == "__main__":
    try:
        open_capture(sys.argv[1])
    except (ValueError, OSError, subprocess.SubprocessError):
        ru = os.environ.get("LANG", "").startswith("ru")
        if sys.argv[1] == "--clipboard":
            message = "Не удалось открыть PNG из буфера обмена" if ru else "Cannot open a PNG from the clipboard"
        else:
            message = "Не удалось открыть снимок" if ru else "Cannot open the screenshot"
        subprocess.run(["notify-send", "Caelestia Media", message], check=False)
        sys.exit(1)
