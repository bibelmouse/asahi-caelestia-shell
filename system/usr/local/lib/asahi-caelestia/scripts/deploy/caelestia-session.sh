#!/usr/bin/env bash
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)

if (( EUID == 0 )) || [[ -z ${WAYLAND_DISPLAY:-} || -z ${HYPRLAND_INSTANCE_SIGNATURE:-} ]]; then
    printf 'Run as the desktop user inside the Hyprland session.\n' >&2
    exit 1
fi

umask 077
smoke=${ASAHI_CAELESTIA_PROFILE:-$HOME/.local/state/asahi-caelestia/current-desktop}
configuration=$smoke/config/caelestia/shell.json
install -d "$smoke/config/caelestia" "$smoke/cache/caelestia" "$smoke/state/caelestia" "$smoke/wallpapers"
if [[ ! -e $configuration ]]; then
    exit 1
fi
if [[ ! -e $smoke/state/caelestia/scheme.json ]]; then
    XDG_STATE_HOME="$smoke/state" python - <<'PY'
from caelestia.utils.scheme import Scheme

scheme = Scheme(None)
scheme.name = "caelestia"
PY
fi

if [[ -f $smoke/config/caelestia/gtk-theme.py ]]; then
    XDG_CONFIG_HOME="$smoke/config" XDG_STATE_HOME="$smoke/state" \
        python "$smoke/config/caelestia/gtk-theme.py"
fi

systemd-run --user --unit=asahi-caelestia-shell --collect \
    --setenv=WAYLAND_DISPLAY="$WAYLAND_DISPLAY" \
    --setenv=HYPRLAND_INSTANCE_SIGNATURE="$HYPRLAND_INSTANCE_SIGNATURE" \
    --setenv=DISPLAY="${DISPLAY:-}" \
    --setenv=LC_ALL=C.UTF-8 \
    --setenv=QT_QPA_PLATFORM=wayland \
    --setenv=GTK_USE_PORTAL="${GTK_USE_PORTAL:-0}" \
    --setenv=XDG_CONFIG_HOME="$smoke/config" \
    --setenv=XDG_STATE_HOME="$smoke/state" \
    --setenv=XDG_CACHE_HOME="$smoke/cache" \
    --setenv=CAELESTIA_WALLPAPERS_DIR="$smoke/wallpapers" \
    -- /usr/bin/quickshell -c caelestia --no-duplicate
