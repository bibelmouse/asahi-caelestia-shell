"""Use one greetd connection and wait for each reply before the next request."""

import json
import os
import socket
import struct
import sys

USER = "@USER@"
SESSION = ["/usr/local/lib/asahi-caelestia/scripts/deploy/graphical-handoff.sh", "session"]
ENVIRONMENT = [
    "XDG_SESSION_TYPE=wayland",
    "XDG_CURRENT_DESKTOP=Hyprland",
    "XDG_SESSION_DESKTOP=Hyprland",
]


def request(connection, stream, kind, **fields):
    payload = json.dumps(dict(type=kind, **fields)).encode("utf-8")
    connection.sendall(struct.pack("=I", len(payload)) + payload)
    size, = struct.unpack("=I", stream.read(4))
    if not 0 < size < 65536:
        raise ValueError("Invalid greetd response size")
    payload = stream.read(size)
    if len(payload) != size:
        raise ValueError("Incomplete greetd response")
    reply = json.loads(payload)
    if not isinstance(reply, dict):
        raise ValueError("Invalid greetd response")
    return reply


def notify(event):
    print(event, flush=True)


def authenticate(connection, stream):
    reply = request(connection, stream, "create_session", username=USER)
    submitted = False
    while reply.get("type") == "auth_message":
        message_type = reply.get("auth_message_type")
        if message_type == "secret":
            notify("password")
            line = sys.stdin.buffer.readline(8192)
            if not line.endswith(b"\n"):
                return "unavailable"
            password = json.loads(line)
            if not isinstance(password, str) or len(password) > 1024:
                return "unavailable"
            reply = request(connection, stream, "post_auth_message_response", response=password)
            del password, line
            submitted = True
        elif message_type in ("info", "error"):
            reply = request(connection, stream, "post_auth_message_response")
        else:
            break
    if reply.get("type") == "success" and submitted:
        reply = request(connection, stream, "start_session", cmd=SESSION, env=ENVIRONMENT)
        if reply.get("type") == "success":
            return "launched"
    elif submitted and reply.get("type") == "error" and reply.get("error_type") == "auth_error":
        return "denied"
    return "error"


def main():
    with socket.socket(socket.AF_UNIX) as connection:
        connection.settimeout(30)
        connection.connect(os.environ["GREETD_SOCK"])
        with connection.makefile("rb") as stream:
            while True:
                event = authenticate(connection, stream)
                if event == "launched":
                    notify(event)
                    return
                if event == "unavailable":
                    return
                notify(event)
                if request(connection, stream, "cancel_session").get("type") != "success":
                    return
                if event == "error" and sys.stdin.buffer.readline(32) != b"retry\n":
                    return


if __name__ == "__main__":
    try:
        main()
    except (OSError, KeyError, ValueError, struct.error):
        # Report only a fixed status and never emit protocol contents.
        notify("unavailable")
