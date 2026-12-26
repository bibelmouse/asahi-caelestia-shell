#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p out/ui
cp ui/* out/ui/
/usr/lib/qt6/moc runtime/host.cpp -o out/host.moc
/usr/lib/qt6/moc runtime/ambient.h -o out/moc_ambient.cpp
g++ -std=c++20 -Wall -Wextra -O2 -Iout runtime/host.cpp out/moc_ambient.cpp -o out/caelestia-touch $(pkg-config --cflags --libs Qt6Quick Qt6Network Qt6DBus)
