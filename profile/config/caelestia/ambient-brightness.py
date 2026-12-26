#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
# Ported from KDE KWin v6.8.4, core/backendoutput.cpp, workspace.cpp and compositor.cpp.
# SPDX-FileCopyrightText: 2018 Roman Gilg <subdiff@gmail.com>
# SPDX-FileCopyrightText: 1999, 2000 Matthias Ettrich <ettrich@kde.org>
# SPDX-FileCopyrightText: 2003, 2006 Lubos Lunak <l.lunak@kde.org>
# SPDX-FileCopyrightText: 2019 Vlad Zahorodnii <vlad.zahorodnii@kde.org>
# SPDX-FileCopyrightText: 2022 Natalie Clarius <natalie_clarius@yahoo.de>
"""One Quickshell child for the J293 panel and shared AOP illuminance."""

import argparse
from bisect import bisect_left, bisect_right
import ctypes as ct
import fcntl
import json
import math
import os
from pathlib import Path
import select
import subprocess
import sys
import tempfile
import time

PANEL = Path("/sys/class/backlight/apple-panel-bl")
IIO = Path("/sys/bus/iio/devices")
LOGIN = "org.freedesktop.login1"
# KWin's empty history only has (0, 1). Bootstrap it with the original
# untrained Caelestia reference pairs, without the old log curve or offsets.
INITIAL = ((0, .08), (4, .14), (20, .25), (85, .42), (250, .60),
           (800, .76), (2500, .91), (8000, 1.))
FRAME = 1 / 60
SAMPLE = .2


class Curve:
    def __init__(self, points=INITIAL):
        self.points = list(points)

    def sample(self, lux):
        i = bisect_left(self.points, lux, key=lambda p: p[0])
        if i == 0:
            return self.points[0][1]
        if i == len(self.points):
            return self.points[-1][1]
        x, y = self.points[i - 1]
        u, v = self.points[i]
        return y + (v - y) * (lux - x) / (u - x)

    def adjust(self, brightness, lux):
        # AutoBrightnessCurve::adjust. Retain the two ends of a plateau.
        p = self.points
        lo = bisect_left(p, lux, key=lambda item: item[0])
        hi = bisect_right(p, lux, key=lambda item: item[0])
        while lo and p[lo - 1][1] >= brightness:
            lo -= 1
        while hi < len(p) and p[hi][1] <= brightness:
            hi += 1
        if lo != hi and p[lo][1] == brightness and p[lo][0] < lux:
            lo += 1
        if hi != lo and p[hi - 1][1] == brightness and p[hi - 1][0] > lux:
            hi -= 1
        del p[lo:hi]
        if not lo or lo == len(p) or p[lo - 1][1] != p[lo][1]:
            p.insert(lo, (lux, brightness))


class Policy:
    def __init__(self, curve, current):
        self.curve = curve
        self.reset(current)

    def reset(self, current):
        self.lux = self.deadline = None
        self.target = current

    def sample(self, lux, now):
        if not math.isfinite(lux) or lux < 0:
            return
        first = self.lux is None
        if lux != self.lux:
            self.lux = lux
            if not first and self.deadline is None:
                self.deadline = now + 2
        # KWin's single-shot window samples the latest value, even if it
        # has stopped changing. Hysteresis is on the target, not on lux.
        if first or (self.deadline is not None and now >= self.deadline):
            self.deadline = None
            value = self.curve.sample(lux)
            if value == 0 or abs(self.target / value - 1) > .20:
                self.target = value

    def manual(self, level):
        self.target = level
        if self.lux is not None:
            self.curve.adjust(level, self.lux)


def frame(current, target, elapsed):
    # Keep sub-step precision, including near black. Don't catch up after stalls.
    gamma = 2.2
    # apple_dcp waits ~42 ms per commit. Don't lump several brightening
    # frames into one visible jump when the synchronous write returns.
    rising = target > current
    distance = min(FRAME if rising else FRAME * 1.5, max(0., elapsed)) * (.5 if rising else .1)
    value = current ** (1 / gamma)
    goal = target ** (1 / gamma)
    if abs(goal - value) <= distance:
        return target
    return (value + math.copysign(distance, goal - value)) ** gamma


def preference_path():
    state = Path(os.environ.get("XDG_STATE_HOME", Path.home() / ".local/state"))
    return state / "caelestia" / "retina-kwin.json"


def read_curve():
    try:
        data = json.loads(preference_path().read_text())
        if not isinstance(data, dict) or data.get("version") != 1:
            return Curve()
        points = data.get("points")
        if not isinstance(points, list) or not points:
            return Curve()
        parsed = []
        for x, y in points:
            if not all(type(v) in (float, int) and math.isfinite(v) for v in (x, y)):
                return Curve()
            if x < 0 or not 0 <= y <= 1 or (parsed and (x <= parsed[-1][0] or y < parsed[-1][1])):
                return Curve()
            parsed.append((x, y))
        return Curve(parsed)
    except (OSError, ValueError, TypeError, OverflowError):
        return Curve()


def save_curve(curve):
    path = preference_path()
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as file:
        json.dump({"version": 1, "points": curve.points}, file, allow_nan=False)
        file.flush()
        os.fsync(file.fileno())
    Path(file.name).replace(path)


def find_sensor():
    for entry in IIO.glob("iio:device*"):
        try:
            if (entry / "name").read_text().strip() == "aop-sensors-als":
                sensor = entry / "in_illuminance_input"
                if sensor.is_file():
                    return sensor
        except OSError:
            continue
    return None


class Backlight:
    """Reuse a system bus connection instead of launching busctl every frame."""

    def __init__(self):
        reply = json.loads(subprocess.check_output(
            ["busctl", "--timeout=2", "--json=short", "get-property", LOGIN,
             "/org/freedesktop/login1/seat/seat0", f"{LOGIN}.Seat", "ActiveSession"],
            text=True, timeout=3))
        session, path = reply["data"]
        if not session or not path.startswith("/org/freedesktop/login1/session/"):
            raise RuntimeError("no local session")
        self.path = path.encode()
        self.maximum = int((PANEL / "max_brightness").read_text())
        self.bus = ct.c_void_p()
        lib = ct.CDLL("libsystemd.so.0")
        self.call = lib.sd_bus_call_method
        self.call.argtypes = [ct.c_void_p] + [ct.c_char_p] * 4 + [ct.c_void_p] * 2 + [ct.c_char_p]
        self.check(lib.sd_bus_open_system(ct.byref(self.bus)))
        self.check(lib.sd_bus_set_method_call_timeout(self.bus, ct.c_uint64(1500000)))

    @staticmethod
    def check(code):
        if code < 0:
            raise OSError(-code, os.strerror(-code))

    def read(self):
        return int((PANEL / "brightness").read_text())

    def write(self, level):
        self.check(self.call(self.bus, LOGIN.encode(), self.path, b"org.freedesktop.login1.Session",
                             b"SetBrightness", None, None, b"ssu", b"backlight",
                             PANEL.name.encode(), ct.c_uint(level)))


def monitor(sensor, panel):
    # The shell owns this child and closes stdin on exit. Never let a reload
    # produce two simultaneous writers.
    lock = Path(os.environ["XDG_RUNTIME_DIR"]) / "caelestia-retina.lock"
    with lock.open("a") as owner:
        fcntl.flock(owner, fcntl.LOCK_EX)
        session(sensor, panel)


def session(sensor, panel):
    maximum = panel.maximum
    requested = panel.read()
    level = requested / maximum
    policy = Policy(read_curve(), level)
    automatic = listen = False
    lux = None
    sequence = 0
    last_report = None
    last = next_sample = time.monotonic()
    delta = time.clock_gettime(time.CLOCK_BOOTTIME) - last
    buffer = b""
    while True:
        now = time.monotonic()
        gap = time.clock_gettime(time.CLOCK_BOOTTIME) - now
        if abs(gap - delta) > .25 or now - last > 4:
            requested = panel.read()
            level = requested / maximum
            policy.reset(level)
            lux = None
            next_sample = now + .6
        delta = gap
        ready, _, _ = select.select([0], [], [], 0)
        manual = None
        if ready:
            data = os.read(0, 65536)
            if not data:
                break
            buffer += data
            lines = buffer.split(b"\n")
            buffer = lines.pop()
            for line in lines:
                command = json.loads(line)
                sequence = command["sequence"]
                if automatic != command["automatic"] or listen != command["listen"]:
                    if automatic != command["automatic"]:
                        if command["automatic"]:
                            policy.curve = read_curve()
                        policy.reset(level)
                    automatic, listen = command["automatic"], command["listen"]
                    next_sample = now
                if command.get("level") is not None:
                    manual = command["level"]
                    if not 0 <= manual <= 1:
                        raise ValueError("invalid level")

        if now >= next_sample or manual is not None:
            current = panel.read()
            if current != requested:
                # A restore or external write is not evidence of user intent.
                requested = current
                level = current / maximum
                policy.target = level
            if (automatic or listen) and sensor:
                try:
                    lux = float(sensor.read_text())
                    if not math.isfinite(lux) or lux < 0:
                        raise ValueError("invalid lux")
                except (ValueError, OSError):
                    lux = None
                    policy.reset(level)
                    sensor = find_sensor()
            elif automatic or listen:
                sensor = find_sensor()
            if automatic and lux is not None:
                policy.sample(lux, now)
            next_sample = now + (SAMPLE if automatic else 2.)

        if manual is not None:
            value = round(manual * maximum)
            if value != requested:
                panel.write(value)
            requested = panel.read()
            level = requested / maximum
            if automatic and requested == value and policy.lux is not None:
                policy.manual(level)
                save_curve(policy.curve)
            else:
                policy.target = level
        elif automatic and policy.target != level:
            level = frame(level, policy.target, now - last)
            value = round(level * maximum)
            if requested != value:
                panel.write(value)
                requested = value
        last = now
        status = ("active" if policy.lux is not None else "waiting") if automatic else ""
        report = (sequence, requested, lux, status, policy.target)
        if last_report != report:
            print(json.dumps(dict(sequence=sequence, level=requested / maximum, status=status,
                                  lux=lux, target=policy.target)), flush=True)
            last_report = report
        wake = min(next_sample, now + FRAME) if automatic and policy.target != level else next_sample
        select.select([0], [], [], max(0., wake - time.monotonic()))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--probe", action="store_true")
    mode.add_argument("--set", type=float, metavar="FRACTION")
    args = parser.parse_args()
    sensor = find_sensor()
    if args.probe:
        print(json.dumps({"available": sensor is not None and (PANEL / "brightness").is_file()}))
        return 0
    try:
        panel = Backlight()
        if args.set is not None:
            if not 0 <= args.set <= 1:
                raise ValueError("invalid brightness")
            panel.write(round(panel.maximum * args.set))
        else:
            monitor(sensor, panel)
    except (OSError, RuntimeError, ValueError, subprocess.SubprocessError) as error:
        print(error, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
