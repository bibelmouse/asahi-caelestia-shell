#!/usr/bin/env bash
# Only affect the internal display and both built-in backlights.
set -euo pipefail
umask 077
[[ $# == 1 && ($1 == on || $1 == off || $1 == touchbar-off) && $EUID != 0 ]]
exec 9>"${XDG_RUNTIME_DIR:?}/asahi-caelestia-keyboard-backlight.lock"
flock -x 9
if [[ $1 == on ]]; then
    hyprctl eval 'hl.dispatch(hl.dsp.dpms({action="enable", monitor="@PANEL@"}))'
fi

login=org.freedesktop.login1
read -r _ _ session < <(busctl --timeout=2 get-property "$login" /org/freedesktop/login1/seat/seat0 "$login.Seat" ActiveSession) || session=
session=${session//\"/}

set_level() {
    [[ $session =~ ^/org/freedesktop/login1/session/[A-Za-z0-9_]+$ ]] &&
        busctl --timeout=2 --allow-interactive-authorization=no call "$login" "$session" "$login.Session" SetBrightness ssu "$@"
}

backlight() {
    local action=$1 subsystem=$2 device=$3 saved=$4 level
    local path=/sys/class/$subsystem/$device
    [[ -r $path/brightness ]] || return 0
    if [[ $action == off ]]; then
        [[ -s $saved ]] || cat "$path/brightness" > "$saved"
        set_level "$subsystem" "$device" 0
    elif [[ -s $saved ]]; then
        read -r level < "$saved"
        [[ $level =~ ^[0-9]+$ && $level -le $(<"$path/max_brightness") ]] || return 1
        if [[ $(<"$path/brightness") == 0 ]] && (( level > 0 )); then
            set_level "$subsystem" "$device" "$level" || return 1
        fi
        : > "$saved"
    fi
}

touchbar_level=$XDG_RUNTIME_DIR/asahi-caelestia-touchbar-level
if [[ $1 == touchbar-off && -S /run/caelestia-bar/panel ]]; then exit 0; fi
if [[ $1 == touchbar-off ]]; then
    if [[ -s $touchbar_level ]]; then set_level backlight 228600000.dsi.0 0; fi
    exit 0
fi

result=0
backlight "$1" leds kbd_backlight "$XDG_RUNTIME_DIR/asahi-caelestia-led-level" || result=1
if [[ ! -S /run/caelestia-bar/panel ]]; then
    backlight "$1" backlight 228600000.dsi.0 "$touchbar_level" || result=1
fi
if [[ $1 == off ]]; then
    hyprctl eval 'hl.dispatch(hl.dsp.dpms({action="disable", monitor="@PANEL@"}))'
    if (( result )); then printf 'Could not blank a built-in backlight\n' >&2; fi
else
    exit "$result"
fi
