pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Components
import Caelestia.Config
import qs.components.controls
import qs.services

RowLayout {
    id: root

    required property bool recording
    property bool controlsDisabled
    readonly property var settings: CaptureSettings.values
    readonly property string mode: recording ? settings.recordingMode : settings.screenshotMode
    readonly property string destination: recording ? settings.recordingDestination : settings.screenshotDestination

    spacing: Tokens.spacing.medium

    function setMode(value: string): void {
        if (recording)
            settings.recordingMode = value;
        else
            settings.screenshotMode = value;
    }

    function toggleDestination(value: string): void {
        if (destination === value)
            return;
        const next = destination === "both" ? (value === "file" ? "clipboard" : "file") : "both";
        if (recording)
            settings.recordingDestination = next;
        else
            settings.screenshotDestination = next;
    }

    ButtonRow {
        spacing: Tokens.spacing.extraSmall

        Option {
            icon: "fullscreen"
            description: CaptureSettings.text("Fullscreen", "Весь экран")
            checked: root.mode === "screen"
            onClicked: root.setMode("screen")
        }

        Option {
            icon: "screenshot_region"
            description: CaptureSettings.text("Region", "Область")
            checked: root.mode === "region"
            onClicked: root.setMode("region")
        }

        Option {
            visible: !root.recording
            icon: "ac_unit"
            description: CaptureSettings.text("Frozen region", "Замороженная область")
            checked: root.mode === "freeze"
            onClicked: root.setMode("freeze")
        }
    }

    ButtonRow {
        spacing: Tokens.spacing.extraSmall

        Option {
            icon: "save"
            description: CaptureSettings.text("Save to disk", "Сохранить на диск")
            checked: root.destination !== "clipboard"
            onClicked: root.toggleDestination("file")
        }

        Option {
            icon: "content_copy"
            description: CaptureSettings.text("Copy to clipboard", "Копировать в буфер")
            checked: root.destination !== "file"
            onClicked: root.toggleDestination("clipboard")
        }
    }

    Item {
        Layout.fillWidth: true
    }

    ButtonRow {
        visible: root.recording && (root.settings.showSystemAudio || root.settings.showMicrophone)
        spacing: Tokens.spacing.extraSmall

        Option {
            visible: root.settings.showSystemAudio
            icon: root.settings.systemAudio ? "volume_up" : "volume_off"
            description: CaptureSettings.text("Record system audio", "Записывать системный звук")
            checked: root.settings.systemAudio
            onClicked: root.settings.systemAudio = !root.settings.systemAudio
        }

        Option {
            visible: root.settings.showMicrophone
            icon: root.settings.microphone ? "mic" : "mic_off"
            description: CaptureSettings.text("Record microphone", "Записывать микрофон")
            checked: root.settings.microphone
            onClicked: root.settings.microphone = !root.settings.microphone
        }
    }

    component Option: IconButton {
        id: option

        required property string description

        type: IconButton.Tonal
        disabled: root.controlsDisabled
        isRound: true
        // Selection is managed by the settings, including clicks on the current mode.
        isToggle: false
        Accessible.name: description
    }
}
