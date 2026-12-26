pragma ComponentBehavior: Bound

import "modules"
import "modules/lock"
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.services

ShellRoot {
    settings.watchFiles: false

    GSFLoader {}

    FileView {
        path: "/var/lib/asahi-caelestia-greeter/display/lock-scheme.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                Colours.load(text(), false);
            } catch (_) {
                // Keep the palette currently on screen until a valid copy arrives.
            }
        }
    }

    WlSessionLock {
        id: sessionLock

        signal unlock
        locked: true

        LockSurface {
            lock: sessionLock
            pam: authentication
        }
    }

    Pam {
        id: authentication

        lock: sessionLock
    }
}
