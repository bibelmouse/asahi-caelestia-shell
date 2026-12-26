pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import qs.components.containers
import qs.modules.bar as Bar

Scope {
    id: root

    required property ShellScreen screen
    required property Bar.BarWrapper bar

    // Keep an antialiasing margin under the visible frame at fractional scale.
    readonly property int frameOverlap: 2

    ExclusionZone {
        anchors.left: true
        frameWidth: contentItem.Config.bar.persistent ? root.bar.exclusiveZone : contentItem.Config.border.thickness
    }

    ExclusionZone {
        anchors.top: true
    }

    ExclusionZone {
        anchors.right: true
    }

    ExclusionZone {
        anchors.bottom: true
    }

    component ExclusionZone: StyledWindow {
        screen: root.screen
        name: "border-exclusion"
        property int frameWidth: contentItem.Config.border.thickness
        exclusiveZone: Math.max(0, frameWidth - root.frameOverlap)
        mask: Region {}
        implicitWidth: 1
        implicitHeight: 1
    }
}
