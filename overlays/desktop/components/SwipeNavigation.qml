import QtQuick

// Natural scrolling: a rightward finger swipe goes back.
// Qt Wayland may deliver a touchpad as a mouse with only angleDelta.
Item {
    id: root
    anchors.fill: parent
    z: 50
    signal navigate(int direction)
    property real distance: 0
    property real vertical: 0
    property bool completed: false
    property double last: 0

    function feed(dx: real, dy: real, now: double, beginning: bool): void {
        if (beginning || now - last > 230) {
            distance = 0;
            vertical = 0;
            completed = false;
        }
        last = now;
        if (completed)
            return;
        distance += dx;
        vertical += Math.abs(dy);
        if (vertical > 14 && vertical > Math.abs(distance))
            completed = true;
        if (!completed && Math.abs(distance) >= 32 && Math.abs(distance) > 1.6 * vertical) {
            completed = true;
            navigate(distance > 0 ? -1 : 1);
        }
    }

    WheelHandler {
        target: null
        orientation: Qt.Horizontal
        acceptedModifiers: Qt.NoModifier
        acceptedDevices: PointerDevice.TouchPad | PointerDevice.Mouse
        onWheel: event => {
            const pixels = event.pixelDelta.x || event.pixelDelta.y;
            const delta = pixels ? event.pixelDelta : event.angleDelta;
            event.accepted = Math.abs(delta.x) > 1.6 * Math.abs(delta.y);
            if (event.phase !== Qt.ScrollMomentum)
                root.feed(delta.x / (pixels ? 1 : 4), delta.y / (pixels ? 1 : 4), Date.now(), event.phase === Qt.ScrollBegin);
        }
    }
}
