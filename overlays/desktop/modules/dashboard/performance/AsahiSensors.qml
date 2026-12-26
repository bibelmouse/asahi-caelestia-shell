pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.services

StyledRect {
    id: root

    required property bool polling
    property var readings: ({ temperatures: {} })
    readonly property var labels: ({
        "NAND Flash Temperature": DesktopInput.text("Накопитель", "Storage"),
        "Battery Hotspot": DesktopInput.text("Батарея", "Battery"),
        "Charge Regulator Temp": DesktopInput.text("Регулятор зарядки", "Charge regulator"),
        "WiFi/BT Module Temp": "Wi-Fi / Bluetooth"
    })
    readonly property var rows: {
        const values = Object.entries(readings.temperatures).map(([name, value]) =>
            [labels[name] ?? name, Units.formatSensorTemp(value)]);
        if (readings.fan != null)
            values.push([DesktopInput.text("Вентилятор", "Fan"),
                DesktopInput.text("%1 об/мин", "%1 rpm").arg(readings.fan)]);
        if (readings.power != null)
            values.push([DesktopInput.text("Мощность системы", "System power"),
                DesktopInput.text("%1 Вт", "%1 W").arg(readings.power)]);
        return values;
    }

    visible: rows.length > 0
    implicitWidth: grid.implicitWidth + Tokens.padding.large * 2
    implicitHeight: grid.implicitHeight + Tokens.padding.medium * 2
    radius: Tokens.rounding.large
    color: Colours.tPalette.m3surfaceContainer

    onPollingChanged: if (polling) sample.running = true
    Component.onCompleted: if (polling) sample.running = true

    Timer {
        interval: 5000
        running: root.polling
        repeat: true
        onTriggered: sample.running = true
    }

    Process {
        id: sample

        command: ["/usr/bin/python", Quickshell.env("XDG_CONFIG_HOME") + "/caelestia/asahi-sensors.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim())
                    root.readings = JSON.parse(text);
            }
        }
    }

    GridLayout {
        id: grid

        anchors.fill: parent
        anchors.leftMargin: Tokens.padding.large
        anchors.rightMargin: Tokens.padding.large
        anchors.topMargin: Tokens.padding.medium
        anchors.bottomMargin: Tokens.padding.medium
        rows: Math.ceil(root.rows.length / 2)
        columns: root.rows.length > 1 ? 2 : 1
        columnSpacing: Tokens.spacing.large
        rowSpacing: Tokens.spacing.small

        Repeater {
            model: root.rows

            delegate: RowLayout {
                required property var modelData
                Layout.fillWidth: true

                StyledText {
                    Layout.fillWidth: true
                    text: parent.modelData[0]
                    font: Tokens.font.label.medium
                    color: Colours.palette.m3onSurfaceVariant
                }
                StyledText {
                    text: parent.modelData[1]
                    font: Tokens.font.label.medium
                }
            }
        }
    }
}
