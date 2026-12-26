#!/usr/bin/env bash
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)

if (( EUID == 0 )) || [[ $# != 1 || -n ${WAYLAND_DISPLAY:-} ]]; then
    printf 'Usage from your local TTY: %s PREPARED_DESKTOP_PATH\n' "$0" >&2
    exit 2
fi

if [[ $1 == --greetd ]]; then
    session=$(/usr/bin/loginctl show-session self -p Service -p Seat -p VTNr -p Remote)
    if ! grep -Fxq 'Service=greetd' <<< "$session" || ! grep -Fxq 'Seat=seat0' <<< "$session" ||
        ! grep -Fxq 'VTNr=7' <<< "$session" || ! grep -Fxq 'Remote=no' <<< "$session"; then
        printf 'The graphical login launcher requires a local greetd session on tty7.\n' >&2
        exit 2
    fi
    profile=$(realpath -e -- "$HOME/.local/state/asahi-caelestia/current-desktop")
    export XDG_CURRENT_DESKTOP=Hyprland XDG_SESSION_DESKTOP=Hyprland
else
    if [[ $(tty) != /dev/tty[0-9]* ]]; then
        printf 'Usage from your local TTY: %s PREPARED_DESKTOP_PATH\n' "$0" >&2
        exit 2
    fi
    profile=$(realpath -- "$1")
fi

[[ -O $profile ]]
[[ -r $profile/config/hypr/hyprland.lua && -r $profile/config/caelestia/shell.json ]]
if pgrep -u "$UID" -x Hyprland >/dev/null; then
    printf 'Exit the current Hyprland session before starting this profile.\n' >&2
    exit 1
fi

stop_shell() {
    if systemctl --user is-active --quiet asahi-caelestia-shell.service; then
        systemctl --user stop asahi-caelestia-shell.service
    fi
}
stop_shell
trap stop_shell EXIT

export XDG_CONFIG_HOME=$profile/config XDG_STATE_HOME=$profile/state XDG_CACHE_HOME=$profile/cache
export ASAHI_CAELESTIA_PROFILE=$profile
export PATH="$profile/config/caelestia/bin:$HOME/.local/bin:${PATH:-/usr/local/bin:/usr/bin}"
export ASAHI_CAELESTIA_SHELL_RUNNER=$root/scripts/deploy/caelestia-session.sh
if [[ $1 == --greetd ]]; then
    start-hyprland -- --config "$profile/config/hypr/hyprland.lua" <&0 &
    compositor=$!
    trap 'kill -TERM "$compositor" 2>/dev/null || true' TERM INT
    wait "$compositor"
else
    start-hyprland -- --config "$profile/config/hypr/hyprland.lua"
fi
