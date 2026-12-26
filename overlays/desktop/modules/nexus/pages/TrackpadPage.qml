pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.modules.nexus.common
import qs.services

PageBase {
    id: root

    property var settings: ({})
    property var pending: ({})
    property bool ready: false
    property bool failed: false

    title: Tr.tr("Trackpad")

    function run(): void {
        if (command.running)
            return;
        const args = Object.keys(pending).length ? [JSON.stringify(pending)] : [];
        pending = {};
        command.command = ["/usr/bin/python", Quickshell.env("XDG_CONFIG_HOME") + "/caelestia/trackpad.py", ...args];
        command.running = true;
    }

    function change(key: string, value: var): void {
        const values = Object.assign({}, settings);
        const changes = Object.assign({}, pending);
        values[key] = value;
        changes[key] = value;
        settings = values;
        pending = changes;
        debounce.restart();
    }

    Component.onCompleted: run()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall

        Process {
            id: command
            stdout: StdioCollector { id: result }
            onExited: exitCode => {
                root.failed = exitCode !== 0;
                if (exitCode === 0) {
                    root.settings = Object.assign(JSON.parse(result.text), root.pending);
                    root.ready = true;
                }
                if (Object.keys(root.pending).length)
                    debounce.restart();
            }
        }

        Timer {
            id: debounce
            interval: 220
            onTriggered: root.run()
        }

        SliderRow {
            first: true
            enabled: root.ready
            icon: "speed"
            label: Tr.tr("Pointer sensitivity")
            value: ((root.settings.sensitivity ?? 0) + 1) / 2
            valueLabel: (root.settings.sensitivity ?? 0).toFixed(2)
            onMoved: value => root.change("sensitivity", Math.round((value * 2 - 1) * 100) / 100)
        }

        SliderRow {
            last: true
            enabled: root.ready
            icon: "swap_vert"
            label: Tr.tr("Scroll speed")
            value: ((root.settings.scroll_factor ?? 0.3) - 0.1) / 1.9
            valueLabel: (root.settings.scroll_factor ?? 0.3).toFixed(2) + "×"
            onMoved: value => root.change("scroll_factor", Math.round((0.1 + value * 1.9) * 100) / 100)
        }

        Repeater {
            model: [
                ["natural_scroll", Tr.tr("Natural scrolling")],
                ["scroll_acceleration", Tr.language === "ru_RU" ? "Ускорение прокрутки" : "Scroll acceleration"],
                ["inertia", Tr.language === "ru_RU" ? "Инерционная прокрутка" : "Inertial scrolling"],
                ["tap_to_click", Tr.tr("Tap to click")],
                ["clickfinger_behavior", Tr.tr("Two-finger secondary click")],
                ["tap_and_drag", Tr.tr("Tap and drag")],
                ["disable_while_typing", Tr.tr("Ignore touches while typing")],
            ]

            ToggleRow {
                required property int index
                required property var modelData
                first: index === 0
                last: index === 6
                enabled: root.ready
                text: modelData[1]
                checked: root.settings[modelData[0]] ?? false
                onToggled: root.change(modelData[0], checked)
            }
        }

        StyledText {
            Layout.fillWidth: true
            text: Tr.tr("Tap with one finger for a primary click and two fingers for a secondary click.")
            color: Colours.palette.m3onSurfaceVariant
            wrapMode: Text.Wrap
        }

        StyledText {
            Layout.fillWidth: true
            visible: root.failed
            text: Tr.tr("Could not apply the trackpad settings.")
            color: Colours.palette.m3error
            wrapMode: Text.Wrap
        }
    }
}
