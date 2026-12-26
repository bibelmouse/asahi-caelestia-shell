pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Components
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.components.filedialog
import qs.services
import qs.modules.launcher.services
import qs.modules.nexus.common

PageBase {
    id: root

    title: Tr.tr("Colours")
    isSubPage: true
    property bool librarySelected
    property string removing
    readonly property var installed: {
        const order = new Map(AppearancePresets.installed.map((key, index) => [key, index]));
        return Array.from(Schemes.list).sort((a, b) =>
            (order.get(a.name + "/" + a.flavour) ?? Infinity) - (order.get(b.name + "/" + b.flavour) ?? Infinity));
    }
    readonly property FileDialog picker: FileDialog {
        title: AppearancePresets.text("Импорт палитры", "Import palette")
        filterLabel: AppearancePresets.text("Палитры Caelestia и Base16", "Caelestia and Base16 palettes")
        filters: ["txt", "yml", "yaml"]
        onAccepted: path => AppearancePresets.run("import", [path])
    }

    onLibrarySelectedChanged: {
        removing = "";
        flickable.cancelFlick();
        Qt.callLater(() => { flickable.contentY = flickable.originY - flickable.topMargin; });
    }

    pinnedControls: ButtonRow {
        spacing: Tokens.spacing.small

        IconTextButton {
            Layout.fillWidth: true
            isRound: true
            icon: "palette"
            text: AppearancePresets.text("Установленные", "Installed")
            type: root.librarySelected ? IconTextButton.Tonal : IconTextButton.Filled
            onClicked: root.librarySelected = false
        }
        IconTextButton {
            Layout.fillWidth: true
            isRound: true
            icon: "language"
            text: AppearancePresets.text("Библиотека", "Library")
            type: root.librarySelected ? IconTextButton.Filled : IconTextButton.Tonal
            onClicked: root.librarySelected = true
        }
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall

        Connections {
            target: AppearancePresets
            function onCompleted(command: string, success: bool): void {
                if (success && command === "delete-palette")
                    root.removing = "";
            }
        }

        StyledText {
            Layout.fillWidth: true
            visible: !root.librarySelected && !!AppearancePresets.error
            text: AppearancePresets.error
            color: Colours.palette.m3error
            wrapMode: Text.WordWrap
        }

        Loader {
            Layout.fillWidth: true
            active: root.librarySelected
            visible: active
            sourceComponent: PaletteLibrary {}
        }

        RowButton {
            first: true
            last: true
            visible: !root.librarySelected
            icon: "upload_file"
            text: AppearancePresets.text("Импорт из файла", "Import from file")
            subtext: "Caelestia TXT · Base16 YAML"
            disabled: AppearancePresets.busy
            onClicked: root.picker.open()
        }

        Repeater {
            model: root.librarySelected ? [] : root.installed

            delegate: ColumnLayout {
                id: row

                required property int index
                required property var modelData
                readonly property bool removable: ["base16", "imported"].includes(modelData.name)
                readonly property bool selected: modelData.name === Colours.scheme && modelData.flavour === Colours.flavour
                readonly property string key: modelData.name + "/" + modelData.flavour

                Layout.fillWidth: true

                RowLayout {
                    Layout.fillWidth: true
                    RowButton {
                        first: row.index === 0
                        last: row.index === root.installed.length - 1
                        text: row.removable ? row.modelData.flavour : row.modelData.name
                        subtext: row.removable ? (row.modelData.name === "base16" ? "Base16" : AppearancePresets.text("Импорт", "Imported")) : row.modelData.flavour
                        icon: "palette"
                        iconLabel.color: "#" + row.modelData.colours.primary
                        trailingIcon: row.selected ? "check" : ""
                        disabled: AppearancePresets.busy
                        onClicked: if (!row.selected)
                            AppearancePresets.run("apply-palette", [row.modelData.name, row.modelData.flavour])
                    }
                    IconButton {
                        visible: row.removable
                        disabled: AppearancePresets.busy
                        icon: "delete"
                        Accessible.name: AppearancePresets.text("Удалить палитру", "Delete palette")
                        onClicked: root.removing = row.key
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    visible: root.removing === row.key
                    StyledText {
                        Layout.fillWidth: true
                        text: AppearancePresets.text("Удалить палитру %1?", "Delete %1?").arg(row.modelData.flavour)
                        wrapMode: Text.WordWrap
                    }
                    TextButton {
                        text: AppearancePresets.text("Отмена", "Cancel")
                        onClicked: root.removing = ""
                    }
                    TextButton {
                        text: AppearancePresets.text("Удалить", "Delete")
                        enabled: !AppearancePresets.busy
                        onClicked: AppearancePresets.run("delete-palette", [row.modelData.name, row.modelData.flavour])
                    }
                }
            }
        }
    }
}
