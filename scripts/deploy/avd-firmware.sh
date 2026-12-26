#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
[[ $EUID != 0 && $MODEL == apple,j293 ]]
upstream=$1
package=/usr/lib/firmware/apple/avd-fw-v2-t0.bin
broken=7e9cea7987e2239acf4f6a0c4e10a1459639a036d7c1cc728f771f05923a029b
[[ -f $package && $(sha256sum "$package" | cut -d' ' -f1) == "$broken" ]] || exit 0
archive=$upstream/firmware.tar
if [[ ! -f $archive ]]; then
    rev=5fad25b3108017abe77fcc40ece5176bc3c4ed91
    git init -q "$STAGE/fw-repo"
    git -C "$STAGE/fw-repo" fetch -q --depth=1 --no-tags https://github.com/AsahiLinux/avd-fw.git "$rev"
    git -C "$STAGE/fw-repo" archive "$rev" > "$archive.pending"
    mv "$archive.pending" "$archive"
fi
echo "d6363017075de1f87460fa249290bc524bd4ee7bed6fd5afe142878689845e90  $archive" | sha256sum --check
mkdir "$STAGE/fw"
cd "$STAGE/fw"
tar -xf "$archive"
sed -i "s/version: run_command.*/version: 'v0.2.1',/" meson.build
meson setup --buildtype=release --cross-file=llvm.ini -Dvideo-codecs=all build
ninja -C build apple/avd-fw-v2-t0.bin
echo '09f2c120ac4aaef292c708028fb03f79a9845239f9fcb456639d286ed60cd36e  build/apple/avd-fw-v2-t0.bin' | sha256sum --check
install -Dm644 build/apple/avd-fw-v2-t0.bin "$STAGE/system/usr/lib/firmware/updates/apple/avd-fw-v2-t0.bin"
install -Dm644 LICENSE "$STAGE/system/usr/local/share/licenses/caelestia-avd-fw/LICENSE"
