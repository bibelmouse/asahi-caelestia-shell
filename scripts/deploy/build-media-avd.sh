#!/usr/bin/env bash
# Build the pinned Asahi VA driver in a new private staging directory. No system install.
set -euo pipefail
umask 077
[[ $# == 1 && $EUID != 0 && $(uname -m) == aarch64 ]]
work=$(realpath -e "$1")
[[ -O $work && ! -e $work/avd && ! -e $work/avd-build ]]
url=https://github.com/AsahiLinux/asahi-va-driver.git
pin=60e1558f1585ebc9519843cb753e957a7cbb1373
if [[ -n ${CAELESTIA_AVD_SOURCE:-} ]]; then
    CAELESTIA_AVD_SOURCE=$(realpath -e "$CAELESTIA_AVD_SOURCE")
fi
mkdir "$work/avd-build"
cd "$work/avd-build"
# Optional local checkout for offline deployment. Ignore local edits and build artifacts.
repo=${CAELESTIA_AVD_SOURCE:-}
if [[ -z $repo ]]; then
    repo=$PWD/upstream
    git -c core.hooksPath=/dev/null init -q "$repo"
    git -C "$repo" -c core.hooksPath=/dev/null fetch --depth=1 --no-tags "$url" "$pin"
fi
mkdir source
git -C "$repo" -c core.autocrlf=false archive --format=tar "$pin" >source.tar
echo '9e11193d340a2af121cebcc7d8e255f8a2892762a31aee99d9d5e27e4ec84941  source.tar' | sha256sum --check
tar -xf source.tar -C source
meson setup --buildtype=release --wrap-mode=nodownload build source
ninja -C build -j 3
readelf -h build/asahi_drv_video.so | grep AArch64
mkdir "$work/avd"
install -m 600 source/COPYING "$work/avd/"
printf '%s\n%s\n' "$url" "$pin" >"$work/avd/SOURCE"
install -m 600 build/asahi_drv_video.so "$work/avd/"
