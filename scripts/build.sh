#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
work=$1
src=$PWD
out=$STAGE/user/.local/lib/caelestia-media
c=$STAGE/profile/config/caelestia
mkdir -p "$out" "$c" "$work/upstream"
if [[ $2 == 1 ]]; then
    bash scripts/deploy/avd-firmware.sh "$work/upstream"
    bash scripts/deploy/build-media-avd.sh "$STAGE"
    mv "$STAGE/avd" "$out/"
fi
photo=configs/photos
/usr/lib/qt6/moc "$photo/main.cpp" -o "$STAGE/main.moc"
/usr/lib/qt6/moc "$photo/player.h" -o "$STAGE/moc_player.cpp"
g++ -I"$STAGE" -std=c++20 -O2 "$photo/main.cpp" "$photo/player.cpp" "$STAGE/moc_player.cpp" \
    -o "$out/caelestia-photos" $(pkg-config --cflags --libs Qt6Widgets Qt6Quick Qt6DBus Qt6OpenGL mpv libavif)
cp "$photo/"*.qml "$photo/caelestia-media.svg" "$out/"
cp "$(find overlays/desktop -name SwipeNavigation.qml -print -quit)" "$out/"
install -m755 configs/thunar/video-thumbnail "$out/"
cc -O2 -shared -fPIC configs/thunar/swipe.c -o "$out/thunar-swipe.so" $(pkg-config --cflags --libs gtk+-3.0) -lm
g++ -std=c++26 -O2 -fPIC -shared $(pkg-config --cflags hyprland cairo xcursor gio-2.0) \
    configs/hyprland/cursor-effects/cursor-effects.cpp -o "$c/asahi-cursor-effects.so" $(pkg-config --libs cairo xcursor gio-2.0)
kinetic=$work/upstream/kinetic
rev=657a8a7cb1cc0a24a06e2dc0947df3e8f4e729ca
if ! git -C "$kinetic" rev-parse --verify "$rev^{commit}" >/dev/null 2>&1; then
    git init -q "$kinetic"
    git -C "$kinetic" fetch --no-tags --depth=1 https://github.com/savonovv/hypr-kinetic-scroll.git "$rev"
fi
git -C "$kinetic" -c core.hooksPath=/dev/null checkout --detach "$rev"
bash scripts/deploy/build-kinetic.sh "$kinetic" "$STAGE/kinetic"
install -m 755 -s "$STAGE/kinetic/hypr-kinetic-scroll.so" "$c/"
cache=$work/downloads
icons=$STAGE/user/.local/share/icons
mkdir -p "$icons"
while read -r hash file; do
    if ! (cd "$cache" && printf '%s  %s\n' "$hash" "$file" | sha256sum --status -c); then
        url=https://github.com/ful1e5/Bibata_Cursor/releases/download/v2.0.7/$file
        if [[ $file == LICENSE ]]; then
            url=https://raw.githubusercontent.com/ful1e5/Bibata_Cursor/35ccfe209a808e40d6c2ca60a46cbe4faf68b690/LICENSE
        fi
        curl -fLsS --retry 3 "$url" -o "$cache/$file"
    fi
done < scripts/deploy/bibata-2.0.7.sha256
(cd "$cache" && sha256sum --check "$src/scripts/deploy/bibata-2.0.7.sha256")
for style in Modern-{Amber,Classic,Ice} Original-{Amber,Classic,Ice}; do
    tar -xf "$cache/Bibata-$style.tar.xz" -C "$icons"
    dir="$icons/Asahi-Bibata-$style"
    mv "$icons/Bibata-$style" "$dir"
    python -IB scripts/deploy/bibata-xcursor.py "$cache/bitmaps.zip" "Bibata-$style" "$dir"
    cp "$cache/LICENSE" "$dir/"
done
if [[ -n $STRIP ]]; then
    cp -R touchbar "$STAGE/"
    cd "$STAGE/touchbar"
    bash qt.sh
    cp -R out "$STAGE/user/.local/lib/caelestia-touch"
    rm -f "$STAGE/user/.local/lib/caelestia-touch/"{host.moc,moc_ambient.cpp}
    mkdir -p "$STAGE/system/usr/local/libexec/caelestia-touch"
    cc -std=c17 -O2 -DDESKTOP_UID="$DESKTOP_UID" $(pkg-config --cflags libdrm) -c runtime/panel.c -o out/panel.o
    rustc --edition=2024 -O runtime/src/bar.rs -C link-arg=out/panel.o -C link-arg=-ldrm -C link-arg=-lc \
        -o "$STAGE/system/usr/local/libexec/caelestia-touch/caelestia-bar"
fi
