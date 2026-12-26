pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

ShellRoot {
    id: root

    settings.watchFiles: false
    property bool reveal: false

    // The full shell signals when its wallpaper has finished appearing.
    IpcHandler {
        target: "desktopEntry"
        function ready(): void { root.reveal = true; }
    }

    Timer {
        running: true
        interval: 2300
        onTriggered: root.reveal = true
    }

    Timer {
        running: root.reveal
        interval: 320
        onTriggered: Qt.quit()
    }

    Variants {
        model: Quickshell.screens.filter(screen => screen.name === "@PANEL@")

        PanelWindow {
            required property ShellScreen modelData
            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            surfaceFormat.opaque: false
            mask: Region {}

            WlrLayershell.namespace: "asahi-desktop-entry"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            Image {
                anchors.fill: parent
                source: "file:///var/lib/asahi-caelestia-greeter/display/wallpaper.jpg"
                sourceSize: Qt.size(1920, 1200)
                fillMode: Image.PreserveAspectCrop
                opacity: root.reveal ? 0 : 1
                Behavior on opacity {
                    NumberAnimation { duration: 280; easing.type: Easing.InOutSine }
                }
            }
        }
    }
}
