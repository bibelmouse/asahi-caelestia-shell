pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.components.filedialog
import qs.components.controls
import qs.modules.nexus.common
import qs.services
import qs.utils

ColumnLayout {
    id: root

    spacing: 0

    property bool recording

    function choose(forRecording: bool): void {
        recording = forRecording;
        // Start in an existing, navigable location even before the first capture.
        picker.cwd = ["Home"];
        picker.open();
    }

    NavRow {
        first: true
        icon: "folder"
        text: CaptureSettings.text("Screenshot folder", "Папка снимков")
        subtext: Paths.shortenHome(CaptureSettings.screenshotFolder)
        onClicked: root.choose(false)
    }

    NavRow {
        icon: "folder"
        text: CaptureSettings.text("Recording folder", "Папка записей")
        subtext: Paths.shortenHome(CaptureSettings.recordingFolder)
        onClicked: root.choose(true)
    }

    SelectRow {
        objectName: "recordingResolution"
        label: CaptureSettings.text("Recording resolution", "Разрешение записи")
        subtext: CaptureSettings.text("Preserves aspect ratio and never upscales", "Пропорции сохраняются, увеличение не применяется")
        active: menuItems.find(item => item.value === CaptureSettings.values.recordingResolution) ?? menuItems[0]
        onSelected: item => CaptureSettings.values.recordingResolution = item.value
        menuItems: [
            MenuItem { value: "source"; text: CaptureSettings.text("Original", "Исходное") },
            MenuItem { value: "1080p"; text: "Full HD · 1080p" },
            MenuItem { value: "720p"; text: "HD · 720p" },
            MenuItem { value: "480p"; text: "SD · 480p" }
        ]
    }

    SelectRow {
        objectName: "recordingFrameRate"
        last: true
        label: CaptureSettings.text("Recording frame rate", "Частота кадров записи")
        active: menuItems.find(item => item.value === CaptureSettings.values.recordingFps) ?? menuItems[2]
        onSelected: item => CaptureSettings.values.recordingFps = item.value
        menuItems: [
            MenuItem { value: "source"; text: CaptureSettings.text("Original (variable)", "Исходная (переменная)") },
            MenuItem { value: "60"; text: CaptureSettings.text("60 fps", "60 кадр/с") },
            MenuItem { value: "30"; text: CaptureSettings.text("30 fps", "30 кадр/с") },
            MenuItem { value: "24"; text: CaptureSettings.text("24 fps", "24 кадр/с") },
            MenuItem { value: "15"; text: CaptureSettings.text("15 fps", "15 кадр/с") }
        ]
    }

    FileDialog {
        id: picker

        foldersOnly: true
        title: root.recording ? CaptureSettings.text("Select recording folder", "Выбрать папку записей")
            : CaptureSettings.text("Select screenshot folder", "Выбрать папку снимков")
        onAccepted: path => {
            if (root.recording)
                CaptureSettings.values.recordings = path;
            else
                CaptureSettings.values.screenshots = path;
        }
    }
}
