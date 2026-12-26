pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.services

PanelWindow {
    id: root

    required property ShellScreen display
    screen: display
    readonly property HyprlandMonitor monitor: Hyprland.monitorFor(display)
    readonly property color tint: /^#[0-9a-f]{6}$/i.test(CursorEffectsSettings.tint) ? CursorEffectsSettings.tint : Colours.palette.m3primary
    readonly property real diameter: Math.max(24, Math.min(96, CursorEffectsSettings.diameter))
    readonly property real strength: Math.max(0, Math.min(1, CursorEffectsSettings.opacity))
    readonly property real glow: Math.max(0, Math.min(1, CursorEffectsSettings.glow))
    required property bool effectsActive
    required property real centerX
    required property real centerY
    readonly property real localX: monitor ? centerX - monitor.x : 0
    readonly property real localY: monitor ? centerY - monitor.y : 0
    readonly property real glowRadius: Math.max(30, Math.min(120, CursorEffectsSettings.glowRadius))
    readonly property bool circle: !CursorEffectsSettings.customCursor
    // Track the edge of the effect so it remains continuous across adjacent outputs.
    readonly property real reach: Math.max(circle ? diameter * 0.5 : 0, glow > 0 ? glowRadius : 0)
    readonly property bool tracking: effectsActive && monitor && reach > 0
        && localX >= -reach && localY >= -reach && localX < display.width + reach && localY < display.height + reach
    property int rippleIndex: 0
    property int playing: 0

    function rippleAt(globalX: real, globalY: real): void {
        if (!monitor)
            return;

        const x = globalX - monitor.x;
        const y = globalY - monitor.y;
        if (x < -diameter || y < -diameter || x >= display.width + diameter || y >= display.height + diameter)
            return;

        ripples.itemAt(rippleIndex)?.launch(x, y);
        rippleIndex = (rippleIndex + 1) % ripples.count;
    }

    anchors {
        left: true
        right: true
        top: true
        bottom: true
    }

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "asahi-cursor-effects"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {}
    color: "transparent"
    visible: effectsActive && strength > 0 && (tracking || playing > 0)

    Item {
        id: halo

        x: root.localX
        y: root.localY
        opacity: root.strength
        visible: root.tracking

        Shape {
            id: light

            readonly property real glowRadius: root.glowRadius
            visible: root.glow > 0
            x: -glowRadius
            y: -glowRadius
            width: glowRadius * 2
            height: width
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: -1
                fillGradient: RadialGradient {
                    centerX: light.glowRadius
                    centerY: light.glowRadius
                    focalX: centerX
                    focalY: centerY
                    centerRadius: light.glowRadius
                    GradientStop { position: 0.0; color: Qt.alpha(root.tint, root.glow * 0.45) }
                    GradientStop { position: 0.13; color: Qt.alpha(root.tint, root.glow * 0.39) }
                    GradientStop { position: 0.29; color: Qt.alpha(root.tint, root.glow * 0.26) }
                    GradientStop { position: 0.46; color: Qt.alpha(root.tint, root.glow * 0.125) }
                    GradientStop { position: 0.63; color: Qt.alpha(root.tint, root.glow * 0.043) }
                    GradientStop { position: 0.80; color: Qt.alpha(root.tint, root.glow * 0.009) }
                    GradientStop { position: 0.93; color: Qt.alpha(root.tint, root.glow * 0.001) }
                    GradientStop { position: 1.0; color: Qt.alpha(root.tint, 0) }
                }

                PathAngleArc {
                    centerX: light.glowRadius
                    centerY: light.glowRadius
                    radiusX: light.glowRadius
                    radiusY: light.glowRadius
                    startAngle: 0
                    sweepAngle: 360
                }
            }
        }

        Rectangle {
            visible: root.circle
            x: -width / 2
            y: -height / 2
            width: root.diameter
            height: width
            radius: width / 2
            antialiasing: true
            color: Qt.alpha(root.tint, 0.11)
            border.color: Qt.alpha(root.tint, 0.72)
            border.width: 1.35
        }
    }

    Repeater {
        id: ripples

        model: 6

        Item {
            id: ripple

            property real progress: 0

            function launch(atX: real, atY: real): void {
                x = atX;
                y = atY;
                progress = 0;
                if (!expansion.running)
                    root.playing++;
                expansion.restart();
            }

            visible: expansion.running
            opacity: root.strength * (1 - progress) ** 2

            NumberAnimation {
                id: expansion

                target: ripple
                property: "progress"
                from: 0
                to: 1
                duration: 420
                easing.type: Easing.OutCubic
                onFinished: root.playing--
            }

            Rectangle {
                x: -width / 2
                y: -height / 2
                width: root.diameter * (0.55 + ripple.progress * 1.45)
                height: width
                radius: width / 2
                antialiasing: true
                color: "transparent"
                border.color: root.tint
                border.width: 2
            }
        }
    }
}
