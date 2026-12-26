#!/usr/bin/env bash
set -euo pipefail

profile=$(realpath -e -- "$HOME/.local/state/asahi-caelestia/current-desktop")
export XDG_CONFIG_HOME=$profile/config XDG_STATE_HOME=$profile/state XDG_CACHE_HOME=$profile/cache
read -r instance socket < <(hyprctl -j instances | python -c '
import json, sys
instances = json.load(sys.stdin)
if len(instances) != 1:
    sys.exit("Expected one Hyprland instance")
print(instances[0]["instance"], instances[0]["wl_socket"])
')
export HYPRLAND_INSTANCE_SIGNATURE=$instance WAYLAND_DISPLAY=$socket
[[ -S $XDG_RUNTIME_DIR/$socket ]]
exec /usr/bin/hypridle -c "$XDG_CONFIG_HOME/hypr/hypridle.conf"
