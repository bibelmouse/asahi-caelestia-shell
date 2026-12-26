pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.modules.nexus.common
import qs.services

ColumnLayout {
    id: root

    readonly property var settings: DisplayAdaptation.settings
    readonly property bool russian: DisplayAdaptation.russian
    spacing: 0

    readonly property var panel: Brightness.getMonitor("@PANEL@")

    SliderRow {
        first: true
        last: !DisplayAdaptation.ambientAvailable
        visible: root.panel !== undefined
        icon: "brightness_medium"
        label: root.russian ? "Яркость" : "Brightness"
        value: root.panel?.brightness ?? 0
        valueLabel: Math.round(value * 100) + "%"
        onMoved: level => root.panel?.setBrightness(level)
    }

    ToggleRow {
        last: true
        visible: DisplayAdaptation.ambientAvailable
        text: root.russian ? "Автояркость (эксперимент)" : "Automatic brightness (experimental)"
        checked: root.settings.automatic
        subtext: {
            if (!checked || !DisplayAdaptation.panelOn)
                return "";
            if (DisplayAdaptation.ambientStatus === "waiting")
                return root.russian ? "Ожидание показаний датчика" : "Waiting for light sensor";
            if (DisplayAdaptation.ambientStatus === "error")
                return root.russian ? "Датчик недоступен" : "Light sensor unavailable";
            return "";
        }
        onToggled: root.settings.automatic = checked
    }

    SectionHeader {
        visible: DisplayAdaptation.nightAvailable
        text: root.russian ? "Ночной режим" : "Night Shift"
    }

    ToggleRow {
        first: true
        last: !checked
        visible: DisplayAdaptation.nightAvailable
        text: root.russian ? "Ночной режим" : "Night Shift"
        checked: root.settings.nightShift
        onToggled: root.settings.nightShift = checked
    }

    SliderRow {
        visible: DisplayAdaptation.nightAvailable && root.settings.nightShift
        icon: "wb_twilight"
        label: root.russian ? "Теплота" : "Warmth"
        value: root.settings.warmth
        valueLabel: Math.round(value * 100) + "%"
        onMoved: amount => root.settings.warmth = amount
    }

    ToggleRow {
        last: !checked
        visible: DisplayAdaptation.nightAvailable && root.settings.nightShift
        text: root.russian ? "По расписанию" : "Schedule"
        checked: root.settings.scheduled
        onToggled: root.settings.scheduled = checked
    }

    TextFieldRow {
        visible: DisplayAdaptation.nightAvailable && root.settings.nightShift && root.settings.scheduled
        label: root.russian ? "Начало" : "From"
        value: root.settings.start
        smallField: true
        maximumLength: 5
        validator: RegularExpressionValidator { regularExpression: /(?:[01]\d|2[0-3]):[0-5]\d/ }
        onEditingFinished: edited => {
            if (DisplayAdaptation.timeValue(edited, -1) >= 0 && edited !== root.settings.end)
                root.settings.start = edited;
        }
    }

    TextFieldRow {
        last: true
        visible: DisplayAdaptation.nightAvailable && root.settings.nightShift && root.settings.scheduled
        label: root.russian ? "Конец" : "To"
        value: root.settings.end
        smallField: true
        maximumLength: 5
        validator: RegularExpressionValidator { regularExpression: /(?:[01]\d|2[0-3]):[0-5]\d/ }
        onEditingFinished: edited => {
            if (DisplayAdaptation.timeValue(edited, -1) >= 0 && edited !== root.settings.start)
                root.settings.end = edited;
        }
    }
}
