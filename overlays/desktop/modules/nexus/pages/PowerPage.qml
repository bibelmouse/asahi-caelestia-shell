pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.modules.nexus.common
import qs.services

PageBase {
    id: root

    readonly property var policy: PowerPolicy.settings
    readonly property int indent: Tokens.spacing.extraLarge

    function translation(en: string, ru: string): string {
        return Tr.language === "ru_RU" ? ru : en;
    }

    function duration(seconds: int): string {
        const minutes = Math.floor(seconds / 60);
        const rest = seconds % 60;
        const m = minutes + translation(" min", " мин");
        const s = rest + translation(" s", " с");
        return minutes ? m + (rest ? " " + s : "") : s;
    }

    function delay(seconds: int): string {
        return duration(seconds) + " · " + duration(Math.round(seconds / 3));
    }

    title: translation("Power", "Питание")

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall

        SectionHeader {
            first: true
            text: root.translation("When idle", "При бездействии")
        }
        ToggleRow {
            first: true
            last: !root.policy.screenOff
            text: root.translation("Turn off screen", "Отключение экрана")
            checked: root.policy.screenOff
            onToggled: root.policy.screenOff = checked
        }
        SliderRow {
            Layout.leftMargin: root.indent
            visible: root.policy.screenOff
            last: true
            icon: "display_settings"
            label: root.translation("Time since last input", "Время бездействия")
            valueLabel: root.delay(root.policy.screenSeconds)
            value: (root.policy.screenSeconds - 30) / 1770
            onMoved: v => root.policy.screenSeconds = 30 + 30 * Math.round(v * 59)
        }
        ToggleRow {
            Layout.leftMargin: root.indent
            first: true
            last: !checked
            enabled: root.policy.screenOff
            text: root.translation("Lock after screen turns off", "Блокировка после отключения экрана")
            checked: root.policy.screenOff && root.policy.idleLock
            onToggled: root.policy.idleLock = checked
        }
        SliderRow {
            Layout.leftMargin: 2 * root.indent
            visible: root.policy.screenOff && root.policy.idleLock
            last: true
            icon: "lock_clock"
            label: root.translation("Lock delay", "Задержка блокировки")
            valueLabel: root.duration(root.policy.lockSeconds)
            value: (root.policy.lockSeconds - 30) / 3570
            onMoved: v => root.policy.lockSeconds = 30 + 30 * Math.round(v * 119)
        }
        ToggleRow {
            first: true
            last: !root.policy.autoSleep
            enabled: !IdleInhibitor.enabled
            text: root.translation("Automatic sleep", "Автоматический сон")
            subtext: IdleInhibitor.enabled
                ? root.translation("Paused by Keep awake", "Приостановлен режимом «Не засыпать»")
                : root.translation("Lock before sleep", "Блокировка перед сном")
            checked: root.policy.autoSleep
            onToggled: root.policy.autoSleep = checked
        }
        SliderRow {
            Layout.leftMargin: root.indent
            visible: root.policy.autoSleep
            enabled: !IdleInhibitor.enabled
            last: true
            icon: "bedtime"
            label: root.policy.screenOff
                ? root.translation("After the screen turns off", "После отключения экрана")
                : root.translation("Time since last input", "Время бездействия")
            valueLabel: root.delay(root.policy.sleepSeconds)
            value: (root.policy.sleepSeconds - 30) / 3570
            onMoved: v => root.policy.sleepSeconds = 30 + 30 * Math.round(v * 119)
        }

        SectionHeader {
            text: root.translation("Exceptions", "Исключения")
        }
        ToggleRow {
            first: true
            text: root.translation("Keep awake", "Не засыпать")
            subtext: root.translation("Blocks idle sleep", "Запрет сна по бездействию")
            checked: IdleInhibitor.enabled
            onToggled: IdleInhibitor.enabled = checked
        }
        ToggleRow {
            text: root.translation("Prevent sleep on AC power", "Не засыпать при питании от сети")
            checked: GlobalConfig.general.idle.inhibitWhenCharging
            onToggled: GlobalConfig.general.idle.inhibitWhenCharging = checked
        }
        ToggleRow {
            last: true
            text: root.translation("During playback", "При воспроизведении")
            subtext: root.translation("Pauses idle timers", "Приостанавливает таймеры бездействия")
            checked: GlobalConfig.general.idle.inhibitWhenAudio
            onToggled: GlobalConfig.general.idle.inhibitWhenAudio = checked
        }

        SectionHeader {
            text: root.translation("Lid and power button", "Крышка и кнопка питания")
        }
        ToggleRow {
            first: true
            enabled: PowerPolicy.controlsReady
            text: root.translation("Sleep when the lid closes", "Сон при закрытии крышки")
            checked: root.policy.lidSleep
            onToggled: root.policy.lidSleep = checked
        }
        SliderRow {
            Layout.leftMargin: root.indent
            visible: PowerPolicy.controlsReady && root.policy.lidSleep
            icon: "laptop_mac"
            label: root.translation("Delay after closing", "Задержка после закрытия")
            valueLabel: root.duration(root.policy.lidSeconds)
            value: (root.policy.lidSeconds - 5) / 295
            onMoved: v => root.policy.lidSeconds = 5 + 5 * Math.round(v * 59)
        }
        InfoRow {
            last: true
            icon: "power_settings_new"
            label: PowerPolicy.controlsReady ? root.translation("Press the power button", "Нажатие кнопки питания") :
                root.translation("Lid and button", "Крышка и кнопка")
            value: PowerPolicy.controlsReady ? root.translation("Lock", "Блокировка") :
                root.translation("System settings", "Системные настройки")
            subtext: !PowerPolicy.controlsReady ? "" :
                root.translation("Screen off in 15 s · Sleep in 30 s", "Экран отключается через 15 с · Сон через 30 с")
        }
    }
}
