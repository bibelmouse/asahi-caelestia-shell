#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Resolve against fresh metadata without leaving the live local DB half-updated.
set -euo pipefail
export LC_ALL=C
[[ $EUID == 0 ]]
db=$(mktemp -d /var/tmp/caelestia-check.XXXXXXXX)
trap 'rm -rf -- "$db"' EXIT
chmod 755 "$db"
cp -a /var/lib/pacman/local "$db/local"
pacman -Sy --dbpath "$db" --logfile "$db/check.log"
pacman -Sup --needed --dbpath "$db" --logfile "$db/check.log" --print-format '%n %v' "$@" > "$db/plan"
for pair in qt6-base=6.12.1 qt6-declarative=6.12.1 qt6-wayland=6.12.1 hyprland=0.57.2; do
    name=$(cut -d= -f1 <<<"$pair")
    expected=$(cut -d= -f2 <<<"$pair")
    version=$(awk -v n="$name" '$1 == n { print $2 }' "$db/plan")
    if [[ -z $version ]]; then version=$(pacman -Q "$name" | cut -d' ' -f2); fi
    if [[ $version != "$expected"-* ]]; then
        printf 'Unsupported %s %s. This release needs %s. Wait for compatible sources.\n' "$name" "$version" "$expected" >&2
        exit 1
    fi
done
printf 'Verified dependency plan (%s packages changing).\n' "$(wc -l < "$db/plan")"
