#!/usr/bin/env bash
# Build the reviewed revision only. Never load a plugin as a build side effect.
set -euo pipefail
umask 077
[[ $# == 2 && $EUID != 0 && $(uname -m) == aarch64 && ! -e $2 ]]
[[ $(pkg-config --modversion hyprland) == 0.57.2 ]]
rev=657a8a7cb1cc0a24a06e2dc0947df3e8f4e729ca
[[ $(git -C "$1" rev-parse HEAD) == "$rev" ]]
mkdir "$2"
git -C "$1" archive "$rev" > "$2"/upstream.tar
echo "3135bd5bc02181646034a0f38028da17a615348151b939c7890fe48340e90ead  $2/upstream.tar" | sha256sum --check
tar -xf "$2/upstream.tar" -C "$2" Makefile main.cpp kinetic.cpp globals.hpp kinetic.hpp
cd "$2"
python - <<'PY'
from pathlib import Path
src = Path("main.cpp")
s = src.read_text()
a = s.index("    // NOTE: version check skipped")
b = s.index("    registerConfigValues();", a)
src.write_text(s[:a] + """    if (std::string_view(__hyprland_api_get_hash()) != __hyprland_api_get_client_hash())
        throw std::runtime_error("Version mismatch");

""" + s[b:])
src = Path("kinetic.cpp")
s = src.read_text().replace("PWIN->m_class", "PWIN->metadata().appID()")
s = s.replace("#include <chrono>", """#include <hyprland/src/config/ConfigManager.hpp>
#include <hyprland/src/managers/SessionLockManager.hpp>
#include <chrono>""")
a = s.index("    const bool touchpadSource")
b = s.index("    if (e.delta == ", a)
s = s[:a] + """    const bool touchpadSource = e.source == WL_POINTER_AXIS_SOURCE_FINGER;
    if (!touchpadSource || !PWIN || !targetKeys.surfaceKey || g_pSessionLockManager->isSessionLocked()) {
        stopKinetic("inactive");
        return;
    }

""" + s[b:]
s = s.replace("    if (getKineticConfigInt(\"stop_on_target_change\", 1) && self->", """    if (g_pSessionLockManager->isSessionLocked() || !targetKeys.surfaceKey ||
        !targetKeys.windowKey || targetKeys.surfaceKey != self->m_scrollTargetSurfaceKey) {
        self->stopKinetic("inactive");
        return 0;
    }
    if (getKineticConfigInt("stop_on_target_change", 1) && self->""")
s = s.replace('    static auto PSCROLLFACTOR = CConfigValue<Hyprlang::FLOAT>("input:touchpad:scroll_factor");', '')
s = s.replace('*PSCROLLFACTOR;', 'Config::mgr()->getDeviceFloat("apple-spi-trackpad", "scroll_factor", "input:touchpad:scroll_factor");')
assert s.count("isSessionLocked()") == 2 and "PSCROLLFACTOR" not in s
src.write_text(s)
PY
make -j2
file hypr-kinetic-scroll.so
