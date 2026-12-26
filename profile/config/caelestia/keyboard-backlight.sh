#!/usr/bin/env bash
set -euo pipefail

case ${1:-} in
    up) direction=1 ;;
    down) direction=-1 ;;
    *) exit 2 ;;
esac
(( $# == 1 )) || exit 2

led=/sys/class/leds/kbd_backlight
login=org.freedesktop.login1
[[ -r $led/brightness && -r $led/max_brightness ]]
exec 9>"${XDG_RUNTIME_DIR:?}/asahi-caelestia-keyboard-backlight.lock"
flock -x 9

read -r _ _ session < <(/usr/bin/busctl --system --timeout=2 get-property \
    "$login" /org/freedesktop/login1/seat/seat0 "$login.Seat" ActiveSession)
session=${session//\"/}
[[ $session =~ ^/org/freedesktop/login1/session/[A-Za-z0-9_]+$ ]]

read -r brightness < "$led/brightness"
read -r maximum < "$led/max_brightness"
step=$(( (maximum + 9) / 10 ))
next=$(( brightness + direction * step ))
if (( next < 0 )); then next=0; fi
if (( next > maximum )); then next=$maximum; fi
if (( next != brightness )); then
    /usr/bin/busctl --system --timeout=2 --allow-interactive-authorization=no call \
        "$login" "$session" "$login.Session" SetBrightness ssu leds kbd_backlight "$next"
fi
