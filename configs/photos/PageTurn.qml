pragma ComponentBehavior: Bound
import QtQuick

Item {
    id: flip
    required property int current
    required property var items
    required property bool animate
    property bool prepared: true
    signal selected(int index)

    // Keep motion in page units so resizing the window cannot break the seam.
    property real progress: 0
    readonly property real shift: progress * width
    property int candidate: -1
    property int queued: -1
    property bool committing: false
    property bool instant: false
    property bool waiting: false
    readonly property bool busy: waiting || slide.running
    readonly property bool turning: busy || progress !== 0
    readonly property int destination: queued >= 0 ? queued : committing ? candidate : current

    property bool tracking: false
    property bool pixels: false
    property bool phased: false
    property bool rejected: false
    property real travel: 0
    property real vertical: 0

    function valid(i: int): bool { return i >= 0 && i < items.length }

    function stop(): void {
        release.stop()
        slide.stop()
        tracking = waiting = committing = false
        travel = vertical = progress = 0
        queued = candidate = -1
    }

    function complete(): void {
        if (committing) selected(candidate)
        progress = 0
        candidate = -1
        committing = false
        const next = queued
        queued = -1
        if (next >= 0 && next !== current) settle(next, true)
        else if (tracking) follow()
    }

    function startSlide(): void {
        if (committing && !prepared) {
            waiting = true
            return
        }
        waiting = false
        const to = !committing ? 0 : candidate > current ? -1 : 1
        if (!animate || progress === to || instant) {
            complete()
            return
        }
        slide.to = to
        slide.duration = committing ? Math.round(100 + 110 * Math.abs(to - progress)) : 130
        slide.easing.type = progress === 0 ? Easing.InOutCubic : Easing.OutCubic
        slide.start()
    }
    onPreparedChanged: if (waiting && prepared) Qt.callLater(tryResume)
    function tryResume(): void {
        if (waiting && prepared) startSlide()
    }

    function settle(i: int, chained: bool): void {
        committing = valid(i) && i !== current
        instant = committing && !chained && Math.abs(i - current) > 1
        if (committing) candidate = i
        startSlide()
    }

    function jump(i: int): void {
        if (!valid(i)) return
        tracking = false
        release.stop()
        // A second key press or stroke updates the destination without
        // rewinding a slide already on screen.
        if (waiting && progress === 0) {
            waiting = false
            queued = -1
            settle(i, true)
        } else if (busy) queued = i
        else settle(i, false)
    }
    function step(direction: int): void {
        jump(destination + direction)
    }

    function follow(): void {
        if (busy) return
        if (rejected || Math.abs(travel) <= Math.max(2, 1.5 * vertical)) {
            progress = 0
            candidate = -1
            return
        }
        candidate = current + (travel < 0 ? 1 : -1)
        const range = Math.max(240, Math.min(440, width * 0.36))
        const amount = Math.tanh(travel / range)
        // Keep the current picture in view if a slow decode is still pending.
        if (!animate) progress = 0
        else if (!valid(candidate)) progress = 0.07 * Math.tanh(3 * amount)
        else progress = prepared ? amount : 0.16 * Math.tanh(6 * amount)
    }

    function endStroke(): void {
        if (!tracking) return
        tracking = false
        release.stop()
        const distance = Math.abs(travel)
        const i = destination + (travel < 0 ? 1 : -1)
        if (!rejected && distance >= 32 && distance > 1.5 * vertical && valid(i))
            jump(i)
        else if (!busy)
            settle(-1, false)
    }

    function feed(dx: real, dy: real, begin: bool, end: bool): void {
        if (!tracking && end && !dx && !dy) return
        if (begin || !tracking) {
            tracking = true
            travel = vertical = 0
            rejected = false
        }
        travel += dx
        vertical += Math.abs(dy)
        if (vertical > 14 && vertical > Math.abs(travel)) rejected = true
        follow()
        if (end) endStroke()
        else release.restart()
    }
    // Guard a lost End, without committing during a small pause.
    Timer { id: release; interval: flip.phased ? 1200 : 145; onTriggered: flip.endStroke() }
    NumberAnimation {
        id: slide
        target: flip
        property: "progress"
        onFinished: flip.complete()
    }
    WheelHandler {
        target: null
        orientation: Qt.Horizontal
        acceptedModifiers: Qt.NoModifier
        acceptedDevices: PointerDevice.TouchPad | PointerDevice.Mouse
        onWheel: e => {
            if (e.phase === Qt.ScrollMomentum) {
                flip.endStroke()
                return
            }
            const begin = e.phase === Qt.ScrollBegin
            const end = e.phase === Qt.ScrollEnd
            // Wayland may deliver a zero-delta Begin that WheelHandler skips.
            // Once pixel events arrive, zeroes are rounding, not angle ticks.
            if (begin || !flip.tracking) {
                flip.pixels = false
                flip.phased = begin || e.phase === Qt.ScrollUpdate
            }
            if (e.pixelDelta.x || e.pixelDelta.y) flip.pixels = true
            const d = flip.pixels ? e.pixelDelta : e.angleDelta
            // A standard wheel notch is 120 eighths of a degree.
            const scale = flip.pixels ? 1 : 32 / 120
            flip.feed(d.x * scale, d.y * scale, begin, end)
            e.accepted = !flip.rejected && Math.abs(flip.travel) > 1.5 * flip.vertical
        }
    }
}
