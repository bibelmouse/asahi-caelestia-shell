pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property alias enabled: preferences.enabled
    property alias tint: preferences.tint
    property alias diameter: preferences.diameter
    property alias opacity: preferences.opacity
    property alias glow: preferences.glow
    property alias glowRadius: preferences.glowRadius
    // Keep the existing saved toggle when upgrading a profile.
    property alias customCursor: preferences.elastic
    property alias style: preferences.style
    property alias colour: preferences.colour
    property alias cursorSize: preferences.cursorSize
    property alias inertia: preferences.inertia
    property alias sensitivity: preferences.sensitivity
    property alias damping: preferences.angularDamping
    property alias returnSpeed: preferences.returnSpeed
    property bool backendFailed: false
    property bool themeFailed: false

    readonly property string themeOptions: [
        style === "Original" ? style : "Modern",
        ["Classic", "Ice", "Amber"].includes(colour) ? colour : "Classic",
        Math.max(16, Math.min(48, cursorSize))
    ].join(" ")
    readonly property string nativeOptions: customCursor
        ? ["pointer", themeOptions, inertia, sensitivity, damping, returnSpeed].join(" ")
        : "pointer off"
    readonly property string directory: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/caelestia"

    FileView {
        id: file

        path: root.directory + "/cursor-effects.json"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onAdapterUpdated: save.restart()

        adapter: JsonAdapter {
            id: preferences

            property bool enabled: false
            property string tint: ""
            property int diameter: 48
            property real opacity: 0.65
            property real glow: 0.55
            property int glowRadius: 64
            property bool elastic: false
            property string style: "Modern"
            property string colour: "Classic"
            property int cursorSize: 24
            property real inertia: 1
            property real sensitivity: 1
            property real angularDamping: 0.85
            property real returnSpeed: 1
        }
    }

    Timer {
        id: save

        interval: 180
        onTriggered: file.writeAdapter()
    }
}
