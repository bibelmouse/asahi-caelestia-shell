pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n
import qs.utils

Singleton {
    id: root

    readonly property alias values: settings
    readonly property bool russian: (Tr.language || Qt.locale().name).startsWith("ru")
    readonly property string recordingFolder: settings.recordings || Paths.recsdir
    readonly property string screenshotFolder: settings.screenshots || Quickshell.env("CAELESTIA_SCREENSHOTS_DIR") || Paths.pictures + "/Screenshots"

    function text(en: string, ru: string): string {
        return russian ? ru : en;
    }

    FileView {
        id: file

        path: Paths.config + "/screen-capture.json"
        blockLoading: true
        printErrors: false
        onAdapterUpdated: writeAdapter()

        JsonAdapter {
            id: settings

            property string screenshots
            property string recordings
            property string recordingMode: "screen"
            property string screenshotMode: "screen"
            property string recordingDestination: "file"
            property string screenshotDestination: "both"
            property string recordingResolution: "source"
            property string recordingFps: "30"
            property bool systemAudio: false
            property bool microphone: false
            property bool showScreenshot: true
            property bool showSystemAudio: true
            property bool showMicrophone: true
            property bool showRecordingList: true
            property bool showScreenshotList: true
            property bool showAutoBrightness: true
            property bool showNightShift: true
        }
    }
}
