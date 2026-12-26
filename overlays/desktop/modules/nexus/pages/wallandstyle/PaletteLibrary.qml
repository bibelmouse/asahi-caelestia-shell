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

    readonly property var matches: AppearancePresets.library.filter(name => name.includes(search.text.trim().toLowerCase()))
    property int limit: 32

    spacing: Tokens.spacing.small

    Component.onCompleted: {
        if (!AppearancePresets.library.length)
            AppearancePresets.run("library", []);
    }

    NexusSearchField {
        id: search

        placeholderText: AppearancePresets.text("Поиск палитр Base16", "Search Base16 palettes")
        onTextChanged: root.limit = 32
    }

    RowButton {
        visible: !AppearancePresets.busy && !AppearancePresets.library.length
            && AppearancePresets.action === "library" && !!AppearancePresets.error
        icon: "refresh"
        text: AppearancePresets.text("Повторить загрузку каталога", "Retry loading the catalogue")
        onClicked: AppearancePresets.run("library", [])
    }

    StyledText {
        Layout.fillWidth: true
        visible: AppearancePresets.busy && AppearancePresets.action === "library"
        text: AppearancePresets.text("Загрузка каталога…", "Loading the catalogue…")
    }

    StyledText {
        Layout.fillWidth: true
        visible: AppearancePresets.cachedLibrary
        text: AppearancePresets.text("Показана последняя сохранённая версия каталога.", "Showing the last cached catalogue.")
        wrapMode: Text.WordWrap
    }

    StyledText {
        Layout.fillWidth: true
        visible: !!AppearancePresets.error && AppearancePresets.action !== "library"
        text: AppearancePresets.error
        color: Colours.palette.m3error
        wrapMode: Text.WordWrap
    }

    StyledText {
        Layout.fillWidth: true
        visible: AppearancePresets.library.length > 0 && !root.matches.length
        text: AppearancePresets.text("Палитры не найдены.", "No matching palettes.")
    }

    Repeater {
        model: root.matches.slice(0, root.limit)

        RowButton {
            required property int index
            required property string modelData

            first: index === 0
            last: index === Math.min(root.matches.length, root.limit) - 1
            icon: "palette"
            trailingIcon: Colours.scheme === "base16" && Colours.flavour === modelData ? "check"
                : AppearancePresets.installed.includes("base16/" + modelData) ? "palette" : "download"
            text: modelData.split("-").map(word => word.charAt(0).toUpperCase() + word.slice(1)).join(" ")
            disabled: AppearancePresets.busy
            onClicked: AppearancePresets.installed.includes("base16/" + modelData)
                ? AppearancePresets.run("apply-palette", ["base16", modelData])
                : AppearancePresets.run("import-online", [modelData])
        }
    }

    RowButton {
        first: true
        last: true
        visible: root.matches.length > root.limit
        icon: "expand_more"
        text: AppearancePresets.text("Показать ещё", "Show more")
        onClicked: root.limit += 32
    }
}
