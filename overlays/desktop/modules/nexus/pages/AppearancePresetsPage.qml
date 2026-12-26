pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Components
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.modules.nexus.common
import qs.services

PageBase {
    id: root

    readonly property var presets: AppearancePresets.presets
    readonly property bool saving: AppearancePresets.busy && AppearancePresets.action === "save"

    title: AppearancePresets.text("Пресеты оформления", "Appearance presets")
    isSubPage: true

    function save(): void {
        if (name.text.trim().length && !saving)
            AppearancePresets.run("save", [name.text.trim(), Wallpapers.actualCurrent || Wallpapers.fallback]);
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.cappedWidth
        spacing: Tokens.spacing.small

        RowLayout {
            spacing: Tokens.spacing.medium

            StyledTextField {
                id: name

                Layout.fillWidth: true
                placeholderText: AppearancePresets.text("Имя пресета", "Preset name")
                maximumLength: 60
                onAccepted: root.save()
            }

            IconTextButton {
                icon: "save"
                text: AppearancePresets.text("Сохранить текущие", "Save current")
                type: IconTextButton.Tonal
                disabled: root.saving || !name.text.trim()
                onClicked: root.save()
            }
        }

        Connections {
            target: AppearancePresets

            function onCompleted(command: string, success: bool): void {
                if (command === "save" && success)
                    name.clear();
            }
        }

        StyledText {
            Layout.fillWidth: true
            visible: AppearancePresets.error.length > 0
            text: AppearancePresets.error
            color: Colours.palette.m3error
            wrapMode: Text.WordWrap
        }

        SectionHeader {
            text: AppearancePresets.text("Автосмена", "Rotation")
        }

        ButtonRow {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            Repeater {
                model: [
                    ["off", "pause", AppearancePresets.text("Выключена", "Off")],
                    ["queue", "repeat", AppearancePresets.text("По очереди", "In order")],
                    ["random", "shuffle", AppearancePresets.text("Случайно", "Random")]
                ]

                IconTextButton {
                    required property var modelData

                    Layout.fillWidth: true
                    isRound: true
                    icon: modelData[1]
                    text: modelData[2]
                    type: AppearancePresets.rotationMode === modelData[0] ? IconTextButton.Filled : IconTextButton.Tonal
                    disabled: !root.presets.length && modelData[0] !== "off"
                    onClicked: {
                        if (AppearancePresets.rotationMode !== modelData[0])
                            AppearancePresets.setSchedule(modelData[0], AppearancePresets.rotationMinutes);
                    }
                }
            }
        }

        StepperRow {
            first: true
            last: true
            label: AppearancePresets.text("Интервал, мин", "Interval, min")
            from: 1
            to: 1440
            value: AppearancePresets.rotationMinutes
            onMoved: minutes => AppearancePresets.setSchedule(AppearancePresets.rotationMode, minutes)
        }

        StyledText {
            Layout.fillWidth: true
            visible: AppearancePresets.state.mode !== "off"
            color: Colours.palette.m3onSurfaceVariant
            text: {
                if (AppearancePresets.rotationError)
                    return AppearancePresets.rotationError;
                const seconds = Math.max(0, Math.ceil((AppearancePresets.state.nextAt - AppearancePresets.now) / 1000));
                const remaining = Math.floor(seconds / 60) + ":" + String(seconds % 60).padStart(2, "0");
                return AppearancePresets.text("До следующей смены: %1", "Next change in %1").arg(remaining);
            }
        }

        SectionHeader {
            text: AppearancePresets.text("Сохранённые", "Saved presets")
        }

        StyledText {
            Layout.fillWidth: true
            visible: !root.presets.length
            text: AppearancePresets.text("Сохрани текущие обои и палитру.", "Save your current wallpaper and palette.")
            color: Colours.palette.m3onSurfaceVariant
            wrapMode: Text.WordWrap
        }

        Repeater {
            model: root.presets

            RowLayout {
                id: row

                required property var modelData

                Layout.fillWidth: true
                spacing: Tokens.spacing.small

                RowButton {
                    readonly property bool applied: row.modelData.id === AppearancePresets.state.last
                        && row.modelData.wallpaper === Wallpapers.actualCurrent
                        && row.modelData.theme.name === Colours.scheme
                        && row.modelData.theme.flavour === Colours.flavour
                        && row.modelData.theme.mode === (Colours.light ? "light" : "dark")

                    first: true
                    last: true
                    icon: "wallpaper"
                    text: row.modelData.name
                    subtext: row.modelData.wallpaper.split("/").pop() + " · " + row.modelData.theme.name + " " + row.modelData.theme.flavour
                    trailingIcon: applied ? "check" : ""
                    onClicked: AppearancePresets.run("apply", [row.modelData.id])
                }

                IconButton {
                    icon: "delete"
                    Accessible.name: AppearancePresets.text("Удалить пресет", "Delete preset")
                    onClicked: AppearancePresets.run("remove", [row.modelData.id])
                }
            }
        }
    }
}
