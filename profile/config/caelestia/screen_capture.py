"""Screen capture commands used by the desktop Caelestia CLI and Utilities."""

import argparse
from contextlib import contextmanager
from datetime import datetime
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
import tempfile
import time
from urllib.parse import unquote, urlsplit


RECORDING_SIZES = {"1080p": (1920, 1080), "720p": (1280, 720), "480p": (854, 480)}
RECORDING_RATES = ("source", "60", "30", "24", "15")


def notify(title, message):
    try:
        subprocess.run(["notify-send", "-a", "Caelestia", title, str(message)], check=False)
    except FileNotFoundError:
        pass


def capture_settings():
    config = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
    try:
        settings = json.loads((config / "caelestia" / "screen-capture.json").read_text())
    except (OSError, ValueError):
        return {}
    return settings if isinstance(settings, dict) else {}


def output_dir(kind, override=None):
    from caelestia.utils.paths import recordings_dir, screenshots_dir

    key = "recordings" if kind == "record" else "screenshots"
    preferred = capture_settings().get(key)
    if not isinstance(preferred, str) or not Path(preferred).is_absolute():
        preferred = None
    return Path(override or preferred or (recordings_dir if kind == "record" else screenshots_dir)).expanduser().resolve()


def clipboard(data, mime):
    subprocess.run(["wl-copy", "--type", mime], input=data, check=True)


def focused_output():
    monitors = json.loads(subprocess.check_output(["hyprctl", "-j", "monitors"]))
    monitor = next((entry for entry in monitors if entry.get("focused")), None)
    if monitor is None:
        raise ValueError("No focused display")
    return monitor["name"]


def region(value):
    if value == "select":
        selection = subprocess.run(["slurp"], stdin=subprocess.DEVNULL, capture_output=True, text=True)
        if selection.returncode != 0:
            return None
        value = selection.stdout.strip()
    compact = re.fullmatch(r"(\d+)x(\d+)\+(-?\d+)\+(-?\d+)", value)
    if compact:
        width, height, x, y = compact.groups()
        value = f"{x},{y} {width}x{height}"
    if not re.fullmatch(r"-?\d+,-?\d+ [1-9]\d*x[1-9]\d*", value):
        raise ValueError("Invalid screen region")
    return value


def timestamp():
    return datetime.now().strftime("%Y%m%d_%H-%M-%S_%f")


def screenshot(args):
    source = None
    if args.from_file:
        value = urlsplit(args.from_file)
        source = Path(unquote(value.path) if value.scheme == "file" else args.from_file)
        data = source.read_bytes()
    else:
        if args.region == "select" and args.directory is None:
            subprocess.run(["qs", "-c", "caelestia", "ipc", "call", "picker", "capture",
                            args.destination, "true" if args.freeze else "false"], check=True)
            return
        if args.freeze:
            raise ValueError("Freeze is available in the Caelestia area picker")
        command = ["grim", "-t", "png"]
        if args.region:
            geometry = region(args.region)
            if geometry is None:
                return
            command += ["-g", geometry]
        else:
            command += ["-o", focused_output()]
        data = subprocess.check_output([*command, "-"])

    path = None
    if args.destination in ("file", "both"):
        directory = output_dir("screenshot", args.directory)
        directory.mkdir(parents=True, exist_ok=True)
        path = directory / f"screenshot_{timestamp()}.png"
        with path.open("xb") as file:
            file.write(data)
    if args.destination in ("clipboard", "both"):
        clipboard(data, "image/png")
    if args.consume and source and source.parent == Path(os.environ["XDG_RUNTIME_DIR"]) and source.name.startswith("caelestia-picker-"):
        source.unlink()
    notify("Screenshot", path or "Copied to clipboard")
    if path:
        print(path)


def runtime():
    instance = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE", os.environ.get("WAYLAND_DISPLAY", ""))
    session = hashlib.sha256(instance.encode()).hexdigest()[:16]
    directory = Path(os.environ["XDG_RUNTIME_DIR"]) / f"asahi-screen-capture-{session}"
    directory.mkdir(mode=0o700, exist_ok=True)
    return directory


@contextmanager
def recorder_state():
    directory = runtime()
    with (directory / "lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        yield directory / "recording.json"


def process_stamp(pid):
    try:
        fields = Path(f"/proc/{pid}/stat").read_text().rsplit(")", 1)[1].split()
        return int(fields[19]) if fields[0] != "Z" else None
    except (OSError, IndexError, ValueError):
        return None


def running(state):
    return bool(state and state["stamp"] is not None and process_stamp(state["pid"]) == state["stamp"])


def stop_recorder(processes):
    for process in filter(running, processes):
        try:
            os.kill(process["pid"], signal.SIGINT)
        except ProcessLookupError:
            pass
    deadline = time.monotonic() + 10
    while any(map(running, processes)) and time.monotonic() < deadline:
        time.sleep(0.05)
    if any(map(running, processes)):
        raise RuntimeError("The recorder is still finalizing")


def audio_input(source):
    return ["-thread_queue_size", "256", "-f", "pulse", "-i", source]


def mix_audio_command(system, mic, output):
    return ["ffmpeg", "-nostdin", "-v", "error", *audio_input(system), *audio_input(mic),
            "-filter_complex", "[0:a][1:a]amix=inputs=2:duration=longest[a]",
            "-map", "[a]", "-c:a", "pcm_s16le", str(output)]


def watch_audio(video_pid):
    while True:
        with recorder_state() as marker:
            if not marker.is_file():
                return
            state = json.loads(marker.read_text())
            audio = state.get("audio")
            if state["pid"] != video_pid or not audio:
                return
            if not all(map(running, (state, audio))):
                stop_recorder([state, audio])
                return
        time.sleep(0.35)


def finish_recording(marker, state, copy_path):
    audio = state.get("audio")
    stop_recorder([state, audio])
    pending = Path(state["pending"])
    path = Path(state["destination"])
    if not pending.is_file() or not pending.stat().st_size:
        pending.unlink(missing_ok=True)
        marker.unlink()
        raise RuntimeError("The recorder produced no video")
    probe = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v:0",
                            "-show_entries", "stream=codec_type", "-of", "csv=p=0", str(pending)],
                           capture_output=True, text=True)
    if probe.returncode != 0 or probe.stdout.strip() != "video":
        marker.unlink()
        raise RuntimeError(f"The recording could not be finalized: {pending}")
    audio_failed = False
    if audio:
        sidecar = Path(audio["path"])
        combined = pending.with_suffix(".mixed.mp4")
        try:
            subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-i", str(pending),
                            "-itsoffset", str(audio["offset"]), "-i", str(sidecar),
                            "-map", "0:v:0", "-map", "1:a:0", "-c:v", "copy", "-c:a", "aac",
                            "-af", "apad", "-shortest", "-y", str(combined)], check=True)
            combined.replace(path)
        except subprocess.CalledProcessError:
            combined.unlink(missing_ok=True)
            pending.replace(path)
            audio_failed = True
        else:
            sidecar.unlink()
            pending.unlink()
    else:
        pending.rename(path)
    marker.unlink()
    if copy_path or state["clipboard"]:
        clipboard((path.as_uri() + "\r\n").encode(), "text/uri-list")
    if audio_failed:
        notify("Recording", f"Audio could not be included. Video: {path}")
    else:
        notify("Recording", "Copied to clipboard" if state.get("clipboard_only") else path)
    print(path)


def recording_video_options(settings):
    resolution = settings.get("recordingResolution")
    if isinstance(resolution, str) and resolution in RECORDING_SIZES:
        width, height = RECORDING_SIZES[resolution]
        # Fit inside the chosen size in either orientation, without upscaling.
        video_filter = (f"scale=w='min(iw,if(gte(iw,ih),{width},{height}))':"
                        f"h='min(ih,if(gte(iw,ih),{height},{width}))':"
                        "force_original_aspect_ratio=decrease:force_divisible_by=2")
    else:
        # yuv420p requires even dimensions, including when a region has an odd edge.
        video_filter = "pad=ceil(iw/2)*2:ceil(ih/2)*2"
    fps = settings.get("recordingFps")
    if fps not in RECORDING_RATES:
        fps = "30"
    return ["-F", video_filter, "-D"] + ([] if fps == "source" else ["-r", fps])


def record(args):
    with recorder_state() as marker:
        state = json.loads(marker.read_text()) if marker.is_file() else None
        if args.status:
            print("running" if running(state) else "idle")
            return
        if args.pause:
            raise ValueError("This recorder supports start and stop")
        if state:
            finish_recording(marker, state, args.clipboard)
            return
        if args.stop:
            return

    geometry = region(args.region) if args.region else None
    if args.region and geometry is None:
        return
    clipboard_only = args.destination == "clipboard"
    directory = runtime() / "clipboard" if clipboard_only else output_dir("record", args.directory)
    directory.mkdir(parents=True, exist_ok=True)
    destination = directory / f"recording_{timestamp()}.mp4"
    pending = directory / f".{destination.name}"
    command = ["wf-recorder", "--no-dmabuf", "-c", "libx264", "-p", "preset=veryfast",
               "-x", "yuv420p", *recording_video_options(capture_settings()), "-f", str(pending)]
    command += ["-g", geometry] if geometry else ["-o", focused_output()]
    system = f'{subprocess.check_output(["pactl", "get-default-sink"], text=True).strip()}.monitor' if args.sound else None
    mic = subprocess.check_output(["pactl", "get-default-source"], text=True).strip() if args.mic else None
    dual_audio = bool(system and mic and system != mic)
    sidecar = pending.with_suffix(".mka")
    if not dual_audio and (system or mic):
        command.append(f"--audio={system or mic}")

    with recorder_state() as marker:
        if marker.is_file():
            return
        workers = []
        with (marker.parent / "recorder.log").open("wb") as log:
            try:
                video_started = time.monotonic()
                video = subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=log,
                                         stderr=subprocess.STDOUT, start_new_session=True)
                workers.append({"pid": video.pid, "stamp": process_stamp(video.pid)})
                if dual_audio:
                    offset = time.monotonic() - video_started
                    audio = subprocess.Popen(mix_audio_command(system, mic, sidecar), stdin=subprocess.DEVNULL,
                                             stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
                    workers.append({"pid": audio.pid, "stamp": process_stamp(audio.pid),
                                    "path": str(sidecar), "offset": offset})
                time.sleep(0.25)
                if not all(map(running, workers)):
                    raise RuntimeError("The recorder could not start")
            except (OSError, RuntimeError):
                stop_recorder(workers)
                pending.unlink(missing_ok=True)
                sidecar.unlink(missing_ok=True)
                raise
        with tempfile.NamedTemporaryFile(mode="w", dir=marker.parent, delete=False) as file:
            json.dump(dict(**workers[0], pending=str(pending), destination=str(destination),
                           clipboard=args.clipboard or args.destination != "file", clipboard_only=clipboard_only,
                           audio=workers[1] if dual_audio else None), file)
        Path(file.name).replace(marker)
        if dual_audio:
            try:
                subprocess.Popen([sys.executable, __file__, "--watch-audio", str(workers[0]["pid"])],
                                 stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                                 stderr=subprocess.DEVNULL, start_new_session=True)
            except OSError:
                stop_recorder(workers)
                marker.unlink()
                pending.unlink(missing_ok=True)
                sidecar.unlink(missing_ok=True)
                raise
    notify("Recording", "Screen recording started")


def main(command, arguments):
    os.umask(0o077)
    parser = argparse.ArgumentParser(prog=f"caelestia {command}")
    parser.add_argument("-r", "--region", nargs="?", const="select")
    parser.add_argument("--directory", type=Path)
    parser.add_argument("--delay", type=float, default=0, help=argparse.SUPPRESS)
    if command == "screenshot":
        parser.add_argument("-f", "--freeze", action="store_true")
        parser.add_argument("--destination", choices=("file", "clipboard", "both"), default="both")
        parser.add_argument("--from-file", help=argparse.SUPPRESS)
        parser.add_argument("--consume", action="store_true", help=argparse.SUPPRESS)
    else:
        parser.add_argument("-s", "--sound", action="store_true", help="include system audio")
        parser.add_argument("--mic", action="store_true", help="include the default microphone")
        parser.add_argument("--destination", choices=("file", "clipboard", "both"), default="file")
        parser.add_argument("-c", "--clipboard", action="store_true", help="copy the saved file URI")
        parser.add_argument("-p", "--pause", action="store_true", help=argparse.SUPPRESS)
        parser.add_argument("--status", action="store_true")
        parser.add_argument("--stop", action="store_true")
    args = parser.parse_args(arguments)
    if not 0 <= args.delay <= 5:
        parser.error("delay must be between 0 and 5 seconds")
    try:
        if args.delay:
            time.sleep(args.delay)
        (screenshot if command == "screenshot" else record)(args)
        return 0
    except (OSError, RuntimeError, ValueError, subprocess.SubprocessError) as error:
        print(error, file=sys.stderr)
        notify("Screen capture", error)
        return 1


if __name__ == "__main__" and len(sys.argv) == 3 and sys.argv[1] == "--watch-audio":
    watch_audio(int(sys.argv[2]))
