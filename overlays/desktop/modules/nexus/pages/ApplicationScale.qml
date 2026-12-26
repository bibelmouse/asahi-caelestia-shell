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

ColumnLayout {
    id: root

    required property real outputScale
    readonly property bool ru: (Tr.language || Qt.locale().name).startsWith("ru")
    readonly property int relative: settings.mode === "custom" ? settings.percent
        : settings.mode === "macos" && outputScale > 0 ? Math.round(100 * ((Quickshell.screens[0]?.width ?? 1440) * outputScale) / (1440 * outputScale)) : 100

    spacing: Tokens.spacing.small
    function t(en: string, ru: string): string { return root.ru ? ru : en }

    FileView {
        id: file
        path: Quickshell.env("XDG_CONFIG_HOME") + "/caelestia/app-display.json"
        blockLoading: true
        printErrors: false
        onAdapterUpdated: save.restart()
        JsonAdapter {
            id: settings
            property string mode: "macos"
            property int percent: 110
            property bool qtWayland: true
            property bool chromiumWayland: true
            property bool gtkWayland: true
            property bool smooth: true
        }
    }
    Timer { id: save; interval: 120; onTriggered: file.writeAdapter() }
    Component.onDestruction: if (save.running) file.writeAdapter()

    SectionHeader { text: root.t("Third-party apps", "Сторонние приложения") }
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 0
        SelectRow {
            first: true
            label: root.t("Interface scale", "Масштаб интерфейса")
            subtext: (settings.mode === "macos" ? "1440 × 900  ·  " : "") + root.relative
                + root.t("% of system size", "% от системного")
            active: menuItems.find(item => item.key === settings.mode)
            onSelected: item => settings.mode = item.key
            menuItems: [
                MenuItem { readonly property string key: "macos"; text: root.t("Like macOS", "Как в macOS") },
                MenuItem { readonly property string key: "custom"; text: root.t("Custom", "Свой") },
                MenuItem { readonly property string key: "system"; text: root.t("System", "Системный") }
            ]
        }
        SliderRow {
            visible: settings.mode === "custom"
            icon: "format_size"
            label: root.t("Relative to system", "Относительно системы")
            valueLabel: settings.percent + "%"
            value: (settings.percent - 75) / 75
            onMoved: amount => settings.percent = 75 + Math.round(15 * amount) * 5
        }
        ToggleRow {
            text: root.t("Native Wayland for Qt", "Нативный Wayland для Qt")
            subtext: root.t("Sharper graphics in Happ and compatible apps", "Устраняет размытие в Happ и совместимых приложениях")
            checked: settings.qtWayland
            onToggled: settings.qtWayland = checked
        }
        ToggleRow {
            text: root.t("Prefer Wayland for Chrome and Electron", "Предпочитать Wayland в Chrome и Electron")
            checked: settings.chromiumWayland
            onToggled: settings.chromiumWayland = checked
        }
        ToggleRow {
            text: root.t("Prefer Wayland for GTK", "Предпочитать Wayland в GTK")
            subtext: root.t("Some GTK apps only scale text", "В части приложений GTK меняется только размер текста")
            checked: settings.gtkWayland
            onToggled: settings.gtkWayland = checked
        }
        ToggleRow {
            last: true
            text: root.t("Smooth scrolling in Chrome", "Плавная прокрутка в Chrome")
            checked: settings.smooth
            onToggled: settings.smooth = checked
        }
    }
    StyledText {
        Layout.fillWidth: true
        Layout.leftMargin: Tokens.padding.large
        Layout.rightMargin: Tokens.padding.large
        color: Colours.palette.m3onSurfaceVariant
        font: Tokens.font.label.small
        wrapMode: Text.Wrap
        text: root.t("Fully quit the app, then reopen it from the launcher. Caelestia apps, Thunar and Kitty keep the system scale.",
                     "Полностью закройте приложение и откройте его из лаунчера. Приложения Caelestia, Thunar и Kitty сохранят системный масштаб.")
    }
}
