pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Caelestia.Config
import Caelestia.I18n
import qs.modules.nexus.common

PageBase {
    id: root
    title: "Touch Bar"
    readonly property bool ru: Tr.language === "ru_RU"
    readonly property string bin: Quickshell.env("XDG_CONFIG_HOME") + "/caelestia/bin/"
    property string backend: ""
    property bool available: false
    property bool failed: false
    function refresh(): void {
        if (!status.running && !change.running)
            status.exec([bin + "caelestia-touch-backend", "status"])
    }
    Component.onCompleted: refresh()
    readonly property Timer poll: Timer {
        interval: 2000
        repeat: true
        running: root.visible
        onTriggered: root.refresh()
    }
    readonly property Process statusWorker: Process {
        id: status
        stdout: SplitParser {
            onRead: line => {
                const state = line.trim().split(" ")
                root.backend = state[0]
                root.available = state[1] === "installed"
            }
        }
        onExited: code => { if (code !== 0) root.backend = "unavailable" }
    }
    readonly property Process changeWorker: Process {
        id: change
        onExited: code => {
            root.failed = code !== 0
            root.refresh()
        }
    }
    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall
        SectionHeader { first: true; text: "Touch Bar Backend" }
        ToggleRow {
            first: true
            last: true
            text: "tiny-dfr   /   caelestia-bar"
            checked: root.backend === "caelestia-bar"
            disabled: change.running || !root.available || !["tiny-dfr","caelestia-bar"].includes(root.backend)
            subtext: {
                if (change.running || root.backend === "switching") return root.ru ? "Переключение…" : "Switching…"
                if (root.failed) return (root.ru ? "Не удалось переключить · " : "Switch failed · ") + root.backend
                if (!root.available) return root.backend + (root.ru ? " · caelestia-bar не установлен" : " · caelestia-bar is not installed")
                return root.backend
            }
            onToggled: {
                const next = checked ? "caelestia-bar" : "tiny-dfr"
                checked = Qt.binding(() => root.backend === "caelestia-bar")
                if (!disabled && next !== root.backend) change.exec([root.bin + "caelestia-touch-backend", next])
            }
        }
        SectionHeader { text: "Caelestia Touch" }
        RowButton {
            first: true
            last: true
            icon: "space_bar"
            iconLabel.color: "transparent"
            Image {
                anchors.centerIn: parent
                parent: openTouch.iconLabel
                width: 30; height: 30
                source: "file://" + Quickshell.env("HOME") + "/.local/share/icons/hicolor/scalable/apps/caelestia-touch.svg"
            }
            id: openTouch
            text: "Open Caelestia Touch"
            subtext: root.ru ? "Профили, виджеты и оформление OLED" : "Profiles, widgets and OLED appearance"
            trailingIcon: "open_in_new"
            onClicked: Quickshell.execDetached([root.bin + "caelestia-touch"])
        }
    }
}
