pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.modules.nexus.common
import qs.services

PageBase {
    id: root

    readonly property bool russian: Tr.language === "ru_RU"
    readonly property color tint: /^#[0-9a-f]{6}$/i.test(CursorEffectsSettings.tint) ? CursorEffectsSettings.tint : Colours.palette.m3primary
    readonly property bool custom: CursorEffectsSettings.enabled && CursorEffectsSettings.customCursor

    title: russian ? "Указатель" : "Pointer"

    function factor(value: real, minimum: real, maximum: real): real {
        return Math.max(0, Math.min(1, (value - minimum) / (maximum - minimum)));
    }

    function amount(value: real, minimum: real, maximum: real): real {
        return Math.round((minimum + value * (maximum - minimum)) * 100) / 100;
    }

    readonly property ColorDialog colorPicker: ColorDialog {
        id: picker

        title: root.russian ? "Цвет эффектов" : "Effect colour"
        onAccepted: CursorEffectsSettings.tint = selectedColor.toString()
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall

        ToggleRow {
            first: true
            text: root.russian ? "Эффекты указателя" : "Pointer effects"
            checked: CursorEffectsSettings.enabled
            onToggled: CursorEffectsSettings.enabled = checked
        }

        ToggleRow {
            enabled: CursorEffectsSettings.enabled
            text: root.russian ? "Тема Bibata и вращение" : "Bibata theme and rotation"
            checked: CursorEffectsSettings.customCursor
            onToggled: CursorEffectsSettings.customCursor = checked
        }

        StyledText {
            Layout.fillWidth: true
            visible: CursorEffectsSettings.enabled && (CursorEffectsSettings.backendFailed || (root.custom && CursorEffectsSettings.themeFailed))
            wrapMode: Text.Wrap
            color: Colours.palette.m3error
            text: CursorEffectsSettings.backendFailed
                ? (root.russian ? "Модуль Hyprland не загрузился." : "The Hyprland module could not load.")
                : (root.russian ? "Тема Bibata недоступна." : "The Bibata theme is unavailable.")
        }

        SelectRow {
            enabled: root.custom
            label: root.russian ? "Форма" : "Shape"
            active: menuItems.find(item => item.text === CursorEffectsSettings.style) ?? menuItems[0]
            onSelected: item => CursorEffectsSettings.style = item.text
            menuItems: [
                MenuItem { text: "Modern" },
                MenuItem { text: "Original" }
            ]
        }

        SelectRow {
            enabled: root.custom
            label: root.russian ? "Палитра" : "Palette"
            active: menuItems.find(item => item.text === CursorEffectsSettings.colour) ?? menuItems[0]
            onSelected: item => CursorEffectsSettings.colour = item.text
            menuItems: [
                MenuItem { text: "Classic" },
                MenuItem { text: "Ice" },
                MenuItem { text: "Amber" }
            ]
        }

        SliderRow {
            last: true
            enabled: root.custom
            icon: "arrow_selector_tool"
            label: root.russian ? "Размер указателя" : "Pointer size"
            value: root.factor(CursorEffectsSettings.cursorSize, 16, 48)
            valueLabel: CursorEffectsSettings.cursorSize + (root.russian ? " пкс" : " px")
            onMoved: v => CursorEffectsSettings.cursorSize = Math.round(root.amount(v, 16, 48))
        }

        StyledText {
            Layout.topMargin: Tokens.spacing.medium
            text: root.russian ? "Вращение" : "Rotation"
        }

        SliderRow {
            first: true
            enabled: root.custom
            icon: "rotate_right"
            label: root.russian ? "Инерция" : "Inertia"
            value: root.factor(CursorEffectsSettings.inertia, 0.5, 2)
            valueLabel: CursorEffectsSettings.inertia.toFixed(2) + "×"
            onMoved: v => CursorEffectsSettings.inertia = root.amount(v, 0.5, 2)
        }

        SliderRow {
            enabled: root.custom
            icon: "speed"
            label: root.russian ? "Чувствительность" : "Sensitivity"
            value: root.factor(CursorEffectsSettings.sensitivity, 0.35, 2.25)
            valueLabel: CursorEffectsSettings.sensitivity.toFixed(2) + "×"
            onMoved: v => CursorEffectsSettings.sensitivity = root.amount(v, 0.35, 2.25)
        }

        SliderRow {
            enabled: root.custom
            icon: "waves"
            label: root.russian ? "Демпфирование" : "Damping"
            value: root.factor(CursorEffectsSettings.damping, 0.45, 1.65)
            valueLabel: CursorEffectsSettings.damping.toFixed(2)
            onMoved: v => CursorEffectsSettings.damping = root.amount(v, 0.45, 1.65)
        }

        SliderRow {
            last: true
            enabled: root.custom
            icon: "history"
            label: root.russian ? "Скорость возврата" : "Return speed"
            value: root.factor(CursorEffectsSettings.returnSpeed, 0.5, 2)
            valueLabel: CursorEffectsSettings.returnSpeed.toFixed(2) + "×"
            onMoved: v => CursorEffectsSettings.returnSpeed = root.amount(v, 0.5, 2)
        }

        StyledText {
            Layout.topMargin: Tokens.spacing.medium
            text: root.russian ? "Подсветка и нажатие" : "Glow and click"
        }

        SliderRow {
            first: true
            enabled: CursorEffectsSettings.enabled
            icon: "circle"
            label: CursorEffectsSettings.customCursor
                ? (root.russian ? "Диаметр волны" : "Ripple diameter")
                : (root.russian ? "Диаметр круга" : "Circle diameter")
            value: (CursorEffectsSettings.diameter - 24) / 72
            valueLabel: CursorEffectsSettings.diameter + (root.russian ? " пкс" : " px")
            onMoved: v => CursorEffectsSettings.diameter = Math.round(24 + v * 72)
        }

        SliderRow {
            enabled: CursorEffectsSettings.enabled
            icon: "opacity"
            label: root.russian ? "Непрозрачность" : "Opacity"
            value: CursorEffectsSettings.opacity
            valueLabel: Math.round(CursorEffectsSettings.opacity * 100) + "%"
            onMoved: v => CursorEffectsSettings.opacity = Math.round(v * 100) / 100
        }

        SliderRow {
            enabled: CursorEffectsSettings.enabled
            icon: "flare"
            label: root.russian ? "Интенсивность свечения" : "Glow intensity"
            value: CursorEffectsSettings.glow
            valueLabel: Math.round(CursorEffectsSettings.glow * 100) + "%"
            onMoved: v => CursorEffectsSettings.glow = Math.round(v * 100) / 100
        }

        SliderRow {
            last: true
            enabled: CursorEffectsSettings.enabled
            icon: "blur_on"
            label: root.russian ? "Радиус свечения" : "Glow radius"
            value: (CursorEffectsSettings.glowRadius - 30) / 90
            valueLabel: CursorEffectsSettings.glowRadius + (root.russian ? " пкс" : " px")
            onMoved: v => CursorEffectsSettings.glowRadius = Math.round(30 + v * 90)
        }

        ToggleRow {
            first: true
            last: true
            enabled: CursorEffectsSettings.enabled
            text: root.russian ? "Цвет из палитры Caelestia" : "Use the Caelestia palette"
            checked: CursorEffectsSettings.tint.length === 0
            onToggled: CursorEffectsSettings.tint = checked ? "" : root.tint.toString()
        }

        RowLayout {
            visible: CursorEffectsSettings.enabled && CursorEffectsSettings.tint.length > 0
            spacing: Tokens.spacing.medium

            Rectangle {
                implicitWidth: 24
                implicitHeight: width
                radius: width / 2
                color: root.tint
                border.color: Colours.palette.m3outline
            }

            StyledText {
                Layout.fillWidth: true
                text: CursorEffectsSettings.tint.toUpperCase()
            }

            Rectangle {
                implicitWidth: label.implicitWidth + Tokens.padding.large * 2
                implicitHeight: label.implicitHeight + Tokens.padding.medium * 2
                color: Colours.palette.m3secondaryContainer
                radius: Tokens.rounding.large

                StyledText {
                    id: label

                    anchors.centerIn: parent
                    color: Colours.palette.m3onSecondaryContainer
                    text: root.russian ? "Выбрать цвет" : "Choose colour"
                }

                StateLayer {
                    radius: parent.radius
                    color: Colours.palette.m3onSecondaryContainer
                    onClicked: {
                        picker.selectedColor = root.tint;
                        picker.open();
                    }
                }
            }
        }
    }
}
