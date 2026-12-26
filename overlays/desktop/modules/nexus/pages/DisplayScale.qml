pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.modules.nexus.common
import qs.services

PageBase {
    id: root

    readonly property string scaleTool: Quickshell.env("XDG_CONFIG_HOME") + "/caelestia/retina-scale.py"
    property real activeScale: 0
    property string failure: ""

    title: Tr.tr("Display")

    function update(args: list<string>): void {
        if (!scaleCommand.running) {
            failure = "";
            scaleCommand.command = ["/usr/bin/python", scaleTool, ...args];
            scaleCommand.running = true;
        }
    }

    Component.onCompleted: update([])

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.cappedWidth
        spacing: Tokens.spacing.medium

        Process {
            id: scaleCommand
            stdout: StdioCollector { id: result }
            onExited: exitCode => {
                if (exitCode === 0)
                    root.activeScale = JSON.parse(result.text).scale;
                else
                    root.failure = Tr.tr("Failed to apply Retina scale.");
            }
        }

        DisplayAdaptationSettings {
            Layout.fillWidth: true
        }

        SectionHeader {
            text: DisplayAdaptation.russian ? "Масштаб" : "Scale"
        }

        SelectRow {
            first: true
            last: true
            label: Tr.tr("Retina scale")
            subtext: DisplayAdaptation.russian ? "Панель и приложения" : "Panel and applications"
            active: menuItems.find(item => Math.abs(item.factor - root.activeScale) < 0.01)
            fallbackText: Tr.tr("Choose")
            onSelected: item => root.update([item.value])
            menuItems: [
                MenuItem {
                    readonly property real factor: 1.6
                    readonly property string value: "1.6"
                    text: "1,6×"
                },
                MenuItem {
                    readonly property real factor: 5 / 3
                    readonly property string value: "1.6666667"
                    text: "1,67×"
                },
                MenuItem {
                    readonly property real factor: 2
                    readonly property string value: "2"
                    text: "2×"
                }
            ]
        }

        ApplicationScale {
            Layout.fillWidth: true
            outputScale: root.activeScale
        }

        StyledText {
            Layout.fillWidth: true
            visible: root.failure !== ""
            text: root.failure
            color: Colours.palette.m3error
            wrapMode: Text.Wrap
        }
    }
}
