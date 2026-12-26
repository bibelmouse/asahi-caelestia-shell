pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

// The Hyprland plugin only follows normal windows, not the launcher layer.
// Use Qt's own flick for the list. A PathView snaps in whole wallpaper steps.
WheelHandler {
    id: motion
    required property var view
    property bool carousel: false
    property bool kinetic: false
    property real speed: 0
    property real previous: 0
    property real carry: 0
    property bool nativeMomentum: false
    property bool coast: false

    target: null
    acceptedModifiers: Qt.NoModifier
    acceptedDevices: PointerDevice.TouchPad | PointerDevice.Mouse
    orientation: Qt.Vertical
    enabled: view.visible && view.count > 1

    property FileView preferences: FileView {
        path: Quickshell.env("XDG_CONFIG_HOME") + "/caelestia/trackpad.conf"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: motion.kinetic = /^inertia=true\s*$/m.test(text())
    }
    property Timer release: Timer {
        interval: 78
        onTriggered: motion.finish()
    }
    property Timer decay: Timer {
        interval: 16
        repeat: true
        onTriggered: {
            motion.move(motion.speed * 0.016)
            motion.speed *= 0.89
            if (Math.abs(motion.speed) < 70) motion.reset()
        }
    }

    function reset(): void {
        release.stop()
        decay.stop()
        if (!carousel && coast) view.cancelFlick()
        previous = carry = speed = 0
        coast = nativeMomentum = false
    }
    onEnabledChanged: if (!enabled) reset()
    onKineticChanged: if (!kinetic) reset()

    function move(delta: real): void {
        if (carousel) {
            carry += delta
            if (Math.abs(carry) >= 48) {
                if (carry > 0) view.decrementCurrentIndex()
                else view.incrementCurrentIndex()
                carry %= 48
            }
        } else {
            const extent = Math.max(0, view.contentHeight - view.height)
            view.contentY = view.originY + Math.max(0, Math.min(extent, view.contentY - view.originY - delta))
        }
    }

    function finish(): void {
        release.stop()
        previous = 0
        if (!kinetic || nativeMomentum || Math.abs(speed) < 120) {
            reset()
            return
        }
        coast = true
        if (carousel) {
            speed = Math.max(-850, Math.min(850, speed))
            decay.start()
        } else if (!(speed > 0 && view.atYBeginning || speed < 0 && view.atYEnd)) {
            view.flick(0, speed)
        }
    }

    onWheel: event => {
        const phased = event.phase !== Qt.NoScrollPhase
        const touch = phased || event.pixelDelta.y !== 0
        if (!touch || !motion.kinetic) {
            motion.reset()
            if (motion.carousel && event.angleDelta.y) {
                motion.move(Math.sign(event.angleDelta.y) * 48)
                event.accepted = true
            } else event.accepted = false
            return
        }

        event.accepted = true
        const now = Date.now()
        if (event.phase === Qt.ScrollBegin || motion.coast || now - motion.previous > 110)
            motion.reset()
        if (event.phase === Qt.ScrollMomentum) motion.nativeMomentum = true
        const delta = event.pixelDelta.y || event.angleDelta.y * 0.25
        if (delta) {
            if (!motion.carousel && motion.view.flicking) motion.view.cancelFlick()
            motion.move(delta)
            const dt = motion.previous ? Math.max(5, now - motion.previous) : 16
            const next = Math.max(-3000, Math.min(3000, 1000 * delta / dt))
            motion.speed = motion.speed * next <= 0 ? next : 0.62 * motion.speed + 0.38 * next
            motion.previous = now
        }
        if (event.phase === Qt.ScrollEnd) {
            if (now - motion.previous > 65) motion.speed = 0
            motion.finish()
        } else motion.release.restart()
    }
}
