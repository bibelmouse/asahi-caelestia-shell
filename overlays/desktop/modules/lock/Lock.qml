pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.components.misc
import qs.services

Scope {
    property alias lock: lock

    WlSessionLock {
        id: lock

        onLockedChanged: {
            if (locked) {
                ShellState.desktopLockActive = true;
                animateBeforeLock.stop();
                ShellState.desktopLockPreparing = false;
            }
        }

        function requestLock(): void {
            if (locked || animateBeforeLock.running)
                return;
            ShellState.desktopLockPreparing = true;
            animateBeforeLock.start();
        }

        signal unlock

        LockSurface {
            lock: lock
            pam: pam
        }
    }

    Timer {
        id: animateBeforeLock

        interval: 180
        onTriggered: lock.locked = true
    }

    Pam {
        id: pam

        lock: lock
    }

    Loader {
        asynchronous: true
        active: true
        onLoaded: active = false

        // Force a load of a screencopy so the one in the lock works
        // My guess is the ICC backend loads async on first request, which if the lock is
        // the first request it fails to capture (because it's async and the compositor
        // refuses capture when locked)
        sourceComponent: ScreencopyView {
            captureSource: Quickshell.screens[0]
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "lock"
        description: "Lock the current session"
        onPressed: lock.requestLock()
    }

    IpcHandler {
        function lock(): void {
            lock.locked = true;
        }

        function isLocked(): bool {
            return lock.locked;
        }

        function isSecure(): bool {
            return lock.secure;
        }

        target: "lock"
    }
}
