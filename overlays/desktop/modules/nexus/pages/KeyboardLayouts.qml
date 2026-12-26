pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.modules.nexus.common
import qs.services

ColumnLayout {
    id: root

    readonly property var layouts: DesktopInput.data.settings.layouts
    readonly property var results: {
        const query = search.text.trim().toLowerCase();
        return query ? DesktopInput.data.layouts.filter(item =>
            !root.layouts.includes(item.code) && (item.code.includes(query) || item.label.toLowerCase().includes(query))).slice(0, 12) : [];
    }
    spacing: Tokens.spacing.extraSmall
    Component.onCompleted: DesktopInput.run("get", [])

    SectionHeader { text: DesktopInput.text("Раскладки клавиатуры", "Keyboard layouts") }
    Repeater {
        model: root.layouts
        delegate: RowLayout {
            required property string modelData
            Layout.fillWidth: true
            InfoRow {
                label: modelData === "ru" ? DesktopInput.text("Русская", "Russian")
                    : DesktopInput.data.layouts.find(item => item.code === modelData)?.label ?? modelData
                value: modelData.toUpperCase()
            }
            IconButton {
                icon: "remove"
                Accessible.name: DesktopInput.text("Удалить раскладку", "Remove layout")
                disabled: DesktopInput.busy || root.layouts.length <= 1
                onClicked: DesktopInput.run("remove-layout", [modelData])
            }
        }
    }
    NexusSearchField {
        id: search

        Layout.fillWidth: true
        placeholderText: DesktopInput.text("Добавить раскладку", "Find a layout to add")
    }
    Repeater {
        model: root.results
        delegate: RowButton {
            required property var modelData
            Layout.fillWidth: true
            text: modelData.label
            subtext: modelData.code.toUpperCase()
            trailingIcon: "add"
            disabled: DesktopInput.busy || root.layouts.length >= 4
            onClicked: {
                DesktopInput.run("add-layout", [modelData.code]);
                search.clear();
            }
        }
    }
    StyledText {
        Layout.fillWidth: true
        visible: DesktopInput.error.length > 0
        text: DesktopInput.error
        color: Colours.palette.m3error
    }
}
