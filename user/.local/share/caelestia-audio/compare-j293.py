#!/usr/bin/env python3
"""Verify the J293 speaker protection chain before and after routing."""
import argparse
import collections
import json
from pathlib import Path
import subprocess as sp
import time

DSP = "audio_effect.j293-convolver"
DSP_OUT = "effect_output.j293-convolver"
RAW = "alsa_output.platform-sound.RawSpeakers"
EQ = "caelestia.j293.contour"
OUT = EQ + ".out"
CONF = Path(__file__).resolve().with_name("j293-contour.conf")


def run(*args):
    return sp.check_output(args, text=True, timeout=4).strip()


def links(data):
    names = {node["id"]: node["info"]["props"]["node.name"]
             for node in data if node["type"] == "PipeWire:Interface:Node"}
    # WirePlumber hides the raw device but exposes its four playback ports.
    raw = {obj["info"]["props"]["node.id"] for obj in data
           if obj["type"] == "PipeWire:Interface:Port" and
           obj["info"]["props"].get("port.alias", "").startswith("RawSpeakers:playback_")}
    if len(raw) != 1:
        raise RuntimeError("Не удалось определить порты J293")
    names.setdefault(raw.pop(), RAW)
    edges = collections.Counter()
    for obj in data:
        if obj["type"] == "PipeWire:Interface:Link":
            info = obj["info"]
            if info["state"] not in ("error", "unlinked"):
                edges[names.get(info["output-node-id"]), names.get(info["input-node-id"])] += 1
    return set(names.values()), edges


def verify(data, enabled):
    nodes, edges = links(data)
    if edges[DSP_OUT, RAW] != 4 or any(dst == RAW and src != DSP_OUT for src, dst in edges):
        raise RuntimeError("Нарушена штатная маршрутизация четырёх каналов J293")
    if DSP not in nodes:
        raise RuntimeError("Нет защищённого выхода J293")
    if not enabled:
        if {EQ, OUT} & nodes:
            raise RuntimeError("Фильтр уже запущен")
        return
    if not {EQ, OUT} <= nodes or edges[OUT, DSP] != 2:
        raise RuntimeError("Нет двух связей Contour с DSP")
    if any(dst == DSP and src != OUT for src, dst in edges):
        raise RuntimeError("Обнаружен поток в обход Contour")
    if any((src == OUT and dst != DSP) or (src == DSP_OUT and dst == EQ)
           or (src == EQ and dst == EQ) for src, dst in edges):
        raise RuntimeError("Неверная маршрутизация Contour")


def check(enabled, require_default=True):
    if run("systemctl", "is-active", "speakersafetyd") != "active":
        raise RuntimeError("Защита динамиков недоступна")
    pid = run("systemctl", "show", "-p", "MainPID", "--value", "speakersafetyd")
    status = (p.read_text().split() for p in Path("/proc/asound/AppleJ293").glob("pcm*c/sub0/status"))
    if not any(s[:4] == ["state:", "RUNNING", "owner_pid", ":"] and s[4] == pid for s in status):
        raise RuntimeError("Не подтверждён канал контроля speakersafetyd")
    if require_default and run("pactl", "get-default-sink") != DSP:
        raise RuntimeError("Для сравнения выберите встроенные динамики J293")
    verify(json.loads(run("pw-dump")), enabled)


def wait_ready(enabled):
    for attempt in range(20):
        try:
            check(enabled, require_default=False)
            return
        except (RuntimeError, sp.SubprocessError):
            if attempt == 19:
                raise
            time.sleep(0.35)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", choices=["before", "after"], required=True)
    wait_ready(parser.parse_args().check=="after")
