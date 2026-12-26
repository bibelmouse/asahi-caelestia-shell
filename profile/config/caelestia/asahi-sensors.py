#!/usr/bin/python
"""Read kernel-reported Apple Silicon sensors with their original meanings."""

import json
from pathlib import Path


def read(path):
    try:
        return path.read_text().strip()
    except OSError:
        return ""


def value(path, divisor):
    try:
        return round(int(read(path)) / divisor, 1)
    except ValueError:
        return None


def sensors(sysfs=Path("/sys/class")):
    data = {"temperatures": {}, "cpu": None, "gpu": None, "fan": None, "power": None}
    for zone in (sysfs / "thermal").glob("thermal_zone*"):
        kind = read(zone / "type").lower().replace("-", "_")
        if kind in {"apple_cpu_thermal", "cpu_thermal"}:
            data["cpu"] = value(zone / "temp", 1000)
        if kind in {"apple_gpu_thermal", "gpu_thermal"}:
            data["gpu"] = value(zone / "temp", 1000)
    for node in (sysfs / "hwmon").glob("hwmon*"):
        if read(node / "name") != "macsmc_hwmon":
            continue
        data["fan"] = value(node / "fan1_input", 1)
        for label in node.glob("power*_label"):
            if read(label) == "Total System Power":
                data["power"] = value(label.with_name(label.name.replace("_label", "_input")), 1_000_000)
        for label in node.glob("temp*_label"):
            name = read(label)
            temperature = value(label.with_name(label.name.replace("_label", "_input")), 1000)
            if name and temperature is not None:
                data["temperatures"][name] = temperature
    return data


if __name__ == "__main__":
    print(json.dumps(sensors()))
