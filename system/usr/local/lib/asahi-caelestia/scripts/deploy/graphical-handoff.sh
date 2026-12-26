#!/usr/bin/env bash
set -euo pipefail

case ${1:-} in
    greeter)
        tag=asahi-caelestia-greeter
        # This D-Bus session ends with the login screen. Never start the
        # screencast/shortcuts backend against its short-lived compositor.
        policy=/etc/greetd/asahi-caelestia/portal-policy
        if [[ -r $policy/xdg-desktop-portal/portals.conf ]]; then
            export XDG_CONFIG_DIRS="$policy:${XDG_CONFIG_DIRS:-/etc/xdg}"
            export GSETTINGS_BACKEND=memory
        fi
        command=(/usr/bin/dbus-run-session /usr/bin/start-hyprland -- --config /etc/greetd/asahi-caelestia/quickshell-hyprland.lua)
        ;;
    session)
        tag=asahi-caelestia-session
        command=(/usr/local/lib/asahi-caelestia/scripts/deploy/start-desktop.sh --greetd)
        ;;
    *) exit 2 ;;
esac

# Clear only the graphics VT. The recovery console on tty1 keeps its normal output.
if [[ -t 0 && $(tty) == /dev/tty7 ]]; then
    printf '\033[H\033[2J\033[3J\033[?25l' > /dev/tty || true
fi

exec /usr/bin/systemd-cat --identifier="$tag" -- "${command[@]}"
