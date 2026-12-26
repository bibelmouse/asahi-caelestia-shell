#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -Eeuo pipefail
umask 022
stage=preflight
trap 'printf "Stopped at %s (line %s). Fix the error and rerun this script.\n" "$stage" "$LINENO" >&2' ERR
die() { printf '%s\n' "$*" >&2; exit 1; }
step() { stage=$1; printf '\n== %s ==\n' "$stage"; }
[[ $EUID -ne 0 && $(uname -m) == aarch64 ]] || die 'Run as your regular ARM64 desktop user.'
[[ $# == 0 || ( $# == 1 && ( $1 == --check || $1 == --update ) ) ]] || die 'Usage: bash install.sh [--check|--update]'
root=$(cd "$(dirname "$0")" && pwd -P)
cd "$root"
[[ -r packages/base.txt && -r scripts/profile.py ]] || die 'Extract the complete project first.'
source /etc/os-release
[[ $ID == archarm ]] || die 'Requires Asahi Alarm Minimal.'
pacman -Q asahi-meta linux-asahi asahi-alarm-keyring archlinuxarm-keyring
for repo in asahi-alarm core extra; do pacman-conf --repo-list | grep -Fx "$repo" >/dev/null || die "Missing $repo. Use the official Minimal image."; done
model=$(tr '\0' '\n' </sys/firmware/devicetree/base/compatible | sed -n '1p')
case "$model" in
    apple,j293|apple,j313) ;;
    *) die "No reviewed desktop profile for $model." ;;
esac
export DESKTOP_UID=$(id -u)
export DESKTOP_NAME=$(id -un)
[[ $DESKTOP_NAME =~ ^[a-zA-Z_][a-zA-Z0-9._-]*[$]?$ && $HOME == "$(getent passwd "$DESKTOP_UID" | cut -d: -f6)" && -O $HOME ]] || die 'Check your account and HOME.'
[[ $HOME =~ ^/[-a-zA-Z0-9_./]+$ ]] || die 'Use a conventional absolute home path.'
export PANEL="" STRIP=""
for path in /sys/class/drm/card*-eDP-*; do
    if [[ -r $path/status && $(cat "$path/status") == connected ]]; then PANEL=$(basename "$path" | cut -d- -f2-); break; fi
done
[[ $PANEL =~ ^eDP-[0-9]+$ ]] || die 'No connected internal display was detected.'
if [[ $model == apple,j293 && -e /dev/input/by-path/platform-235100000.spi-cs-0-event && -e /dev/input/by-path/platform-23510c000.spi-cs-0-event-kbd && -e /dev/input/by-path/platform-macsmc-input-event && -e /dev/dri/by-path/platform-228200000.display-pipe-card && -f /sys/class/backlight/228600000.dsi.0/brightness ]]; then
    for path in /sys/class/drm/card*-DSI-*; do
        if [[ $path == *-DSI-1 && -r $path/modes && $(cat "$path/status") == connected ]] && grep -Fxq '60x2008' "$path/modes"; then STRIP=$(basename "$path" | cut -d- -f2-); break; fi
    done
fi
export MODEL="$model"
use_avd=0
if [[ $model == apple,j293 && -e /dev/media/by-path/platform-269070000.video-codec-media-controller ]]; then use_avd=1; fi
printf 'Model %s, internal panel %s, Touch Bar %s, AVD %s\n' "$model" "$PANEL" "$STRIP" "$use_avd"
mem=$(awk '/^MemTotal:/ {print $2}' /proc/meminfo)
((mem>=7000000)) || die 'At least 8 GB installed RAM is required.'
for path in / "$HOME"; do
    free=$(df -Pk "$path" | awk 'END {print $4}')
    ((free>=12582912)) || die "Allow 12 GiB free on $path."
done
command -v sudo >/dev/null || die 'Install sudo from the Minimal administrator account.'
mapfile -t packages <packages/base.txt
packages+=(asahi-audio speakersafetyd)
if [[ -n $STRIP ]]; then packages+=(rust tiny-dfr); fi
if [[ $use_avd == 1 ]]; then packages+=(lld llvm); fi
if [[ -L /etc/systemd/system/display-manager.service && $(readlink -f /etc/systemd/system/display-manager.service) != /etc/systemd/system/asahi-caelestia-greetd.service ]]; then
    die 'Another display manager is enabled. No changes were made.'
fi
python -IB scripts/profile.py preflight
curl --connect-timeout 12 --retry 2 -fsSL --max-time 40 https://github.com/caelestia-dots/shell -o /dev/null
step 'Check repositories and supported package versions'
sudo -v
sudo /usr/bin/bash scripts/resolve.sh "${packages[@]}"
if [[ ${1:-} == --check ]]; then
    printf 'Preflight OK. No changes made.\n'
    exit 0
fi
if [[ $use_avd == 1 ]]; then
    printf 'On J293 only, avd-fw 0.2 with the known broken checksum gets a local 0.2.1 override and a package update check.\n'
fi
printf 'Installs the desktop and dependencies, performs a full system update and enables graphical login on tty7 for %s.\n' "$DESKTOP_NAME"
printf 'Your existing edited files will be protected. Inspect pacman transaction prompts before accepting.\n'
work=$HOME/.cache/asahi-caelestia-shell
mkdir -p "$work"
[[ -O $work && ! -L $work ]]
chmod 700 "$work"
exec 9>"$work/lock"
flock -n 9 || die 'Another installation is running.'
step 'Signed Asahi and Arch packages'
sudo /usr/bin/env LC_ALL=C pacman -Syu --needed "${packages[@]}" 2>&1 | tee "$work/transaction.log"
if grep -qE '^(error: command failed to execute correctly|==> ERROR:)' "$work/transaction.log"; then
    die "A distribution hook failed. Check $work/transaction.log before resuming. Do not reboot until the underlying issue is resolved."
fi
[[ $(pkg-config --modversion Qt6Core) == 6.12.1 && $(pkg-config --modversion hyprland) == 0.57.2 ]] || die 'This release requires Qt 6.12.1 and Hyprland 0.57.2. Do not downgrade individual packages.'
step 'Native Caelestia packages'
export CMAKE_BUILD_PARALLEL_LEVEL=2 MAKEFLAGS=-j2
export SRCDEST="$work/downloads"
mkdir -p "$SRCDEST"
for name in libcava m3shapes python-materialyoucolor ttf-rubik-vf quickshell caelestia-cli caelestia-shell; do
    recipe="$root/packages/pkgbuilds/$name"
    build="$work/pkg/$name"
    mkdir -p "$build"
    cp "$recipe/PKGBUILD" "$build/"
    if [[ $name == caelestia-shell ]]; then cp configs/caelestia/i18n/*.po "$build/"; fi
    (
        cd "$build"
        key=$(sha256sum PKGBUILD | cut -d" " -f1)
        if [[ $name == caelestia-shell ]]; then key=$(find . -maxdepth 1 -type f \( -name PKGBUILD -o -name '*.po' \) -print0 | sort -z | xargs -0 sha256sum | sha256sum | cut -d' ' -f1); fi
        if [[ -e ".installed-$key" && ${1:-} != --update ]] && pacman -Qk "$name" >/dev/null && pacman -Q "$name" | cmp -s - ".installed-$key"; then exit 0; fi
        makepkg --cleanbuild --clean --force --noconfirm
        mapfile -t files < <(makepkg --packagelist)
        [[ ${#files[@]} == 1 && -f ${files[0]} ]]
        sudo pacman -U "${files[0]}"
        pacman -Q "$name" >".installed-$key"
    )
done
step 'Desktop applications and input plugins'
stage_dir=$(mktemp -d "$work/stage.XXXXXXXX")
trap '[[ $stage_dir == "$work"/stage.???????? ]] && rm -rf -- "$stage_dir"' EXIT
export STAGE="$stage_dir"
bash scripts/build.sh "$work" "$use_avd"
step 'Stage profile and services'
python -IB scripts/profile.py prepare
step 'Install managed configuration'
sudo /usr/bin/python -IB scripts/profile.py system "$STAGE" "$DESKTOP_UID" "$DESKTOP_NAME"
python -IB scripts/profile.py user
step 'Verify configuration and enable the next login'
sudo /usr/bin/python -IB scripts/profile.py enable "$STAGE" "$DESKTOP_UID" "$DESKTOP_NAME"
printf 'Desktop installed. Reboot when ready. tty1 remains available for recovery.\n'
