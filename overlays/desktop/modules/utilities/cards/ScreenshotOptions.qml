pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import qs.components
import qs.services

StyledRect {
    id: root

    required property ScreenState screenState
    required property var props
    required property bool expanded
    signal expansionRequested
    readonly property var settings: CaptureSettings.values

    implicitHeight: layout.implicitHeight + layout.anchors.margins * 2
    radius: Tokens.rounding.large
    color: Colours.tPalette.m3surfaceContainer

    function capture(): void {
        screenState.utilities = false;
        screenState.sidebar = false;
        const command = ["caelestia", "screenshot", "--delay", "0.35", "--destination", settings.screenshotDestination];
        if (settings.screenshotMode !== "screen")
            command.push("--region");
        if (settings.screenshotMode === "freeze")
            command.push("--freeze");
        Quickshell.execDetached(command);
    }

    ColumnLayout {
        id: layout

        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.medium

        CaptureHeader {
            Layout.fillWidth: true
            icon: "screenshot_monitor"
            title: CaptureSettings.text("Screenshot", "Снимок экрана")
            action: CaptureSettings.text("Take a screenshot", "Сделать снимок")
            actionIcon: "photo_camera"
            expanded: root.expanded
            onExpansionRequested: root.expansionRequested()
            onActivated: root.capture()
        }

        CaptureOptions {
            Layout.fillWidth: true
            visible: root.expanded
            recording: false
        }

        Loader {
            Layout.fillWidth: true
            active: root.expanded && root.settings.showScreenshotList
            visible: active

            sourceComponent: CaptureHistory {
                props: root.props
                screenState: root.screenState
                screenshots: true
            }
        }
    }
}
