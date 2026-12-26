//@ pragma Env QS_CRASHREPORT_URL=https://github.com/caelestia-dots/shell/issues/new?template=crash.yml
//@ pragma DefaultEnv QS_NO_RELOAD_POPUP=1
//@ pragma DefaultEnv QS_DROP_EXPENSIVE_FONTS=1
//@ pragma DefaultEnv QSG_RENDER_LOOP=threaded
//@ pragma DefaultEnv QT_QUICK_FLICKABLE_WHEEL_DECELERATION=5200

import "modules"
import "modules/drawers"
import "modules/background"
import "modules/areapicker"
import "modules/lock"
import QtQuick
import Quickshell
import qs.services

ShellRoot {
    id: root

    settings.watchFiles: false

    Binding {
        target: ShellState
        property: "shellRoot"
        value: root
    }

    GSFLoader {}
    ServiceLoader {}
    TouchSession {}

    Background {}
    Drawers {
        sessionLocked: ShellState.desktopLockActive
    }
    AreaPicker {}
    Lock {
        id: lock
    }

    CursorEffects {
        locked: ShellState.desktopLockActive
    }

    Component.onCompleted: {
        PowerPolicy.session = lock.lock;
        AppearancePresets.run("status", []);
        DesktopLanguage.language;
        DefaultApps.choices;
    }

    Shortcuts {}
    BatteryMonitor {}
    IdleMonitors {
        lock: lock
    }
}
