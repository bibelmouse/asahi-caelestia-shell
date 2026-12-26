#!/usr/bin/env bash
set -euo pipefail

if [[ ${1:-} == publish-greeter ]]; then
    active=$HOME/.local/state/asahi-caelestia/current-desktop/config
    display=/var/lib/asahi-caelestia-greeter/display
    # Test sessions and greeter processes must not publish over the active desktop profile.
    [[ -d $active && -n ${XDG_CONFIG_HOME:-} && $XDG_CONFIG_HOME -ef $active ]] || exit 0
    [[ -d $display && -O $display && ! -L $display ]] || exit 0
    shift
    if [[ $# == 1 && $1 == off ]]; then
        selection=off
    else
        [[ $# == 3 && $1 =~ ^(Modern|Original)$ && $2 =~ ^(Classic|Ice|Amber)$ && $3 =~ ^[0-9]{2}$ ]]
        (( 10#$3 >= 16 && 10#$3 <= 48 ))
        selection="Asahi-Bibata-$1-$2 $((10#$3))"
    fi
    pending=$(mktemp "$display/.cursor-theme.XXXXXXXX")
    trap 'rm -f -- "$pending"' EXIT
    printf '%s\n' "$selection" > "$pending"
    chmod 644 "$pending"
    mv -fT -- "$pending" "$display/cursor-theme"
    exit 0
fi

[[ $# == 1 && -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]]
directory=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
plugin=$directory/asahi-cursor-effects.so
[[ -O $plugin && -f $plugin && ! -L $plugin ]]

loaded() {
    /usr/bin/hyprctl -j plugin list | /usr/bin/python -c '
import json, sys
plugins = json.load(sys.stdin)
sys.exit(not any(plugin["name"] == "asahi-cursor-effects" for plugin in plugins))
'
}

compatible() {
    # A packaging rebuild can leave the compositor ABI unchanged. Check both
    # the running server and the binary on disk before loading native code.
    /usr/bin/python -I -c '
import json, subprocess, sys
expected = "11cbc6c577b84ffb1edf4df3fc5b6128c3ae6947_aq_0.16_hu_0.14_hg_0.8_hc_0.1_hlg_0.6"
for cmd in (["/usr/bin/Hyprland", "--version-json"], ["/usr/bin/hyprctl", "-j", "version"]):
    build = json.loads(subprocess.check_output(cmd, timeout=4))
    if build.get("dirty") is not False or build.get("abiHash") != expected:
        sys.exit("Cursor Effects: review and rebuild for the new Hyprland ABI")
'
}

case $1 in
    enable)
        compatible
        if ! loaded; then /usr/bin/hyprctl plugin load "$plugin"; fi
        loaded
        ;;
    disable)
        if loaded; then
            /usr/bin/hyprctl plugin unload "$plugin"
            ! loaded
        fi
        ;;
    *) exit 2 ;;
esac
