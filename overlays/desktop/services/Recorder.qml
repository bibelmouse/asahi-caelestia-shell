pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property bool paused: false
    property bool running: false
    property bool busy: capture.running
    property int elapsed: 0
    property int refCount: 0

    function start(args = []): void {
        if (!busy && !running)
            capture.exec(["caelestia", "record", ...args]);
    }

    function stop(): void {
        if (!busy && running)
            capture.exec(["caelestia", "record", "--stop"]);
    }

    Process {
        id: capture
        onExited: status.running = true
    }

    Process {
        id: status
        command: ["caelestia", "record", "--status"]
        stdout: SplitParser {
            onRead: line => {
                const active = line.trim() === "running";
                if (!capture.running && active !== root.running) {
                    root.running = active;
                    root.elapsed = 0;
                }
            }
        }
    }

    Timer {
        interval: 1000
        running: root.refCount > 0 || root.running
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (!capture.running)
                status.running = true;
        }
    }

    Connections {
        target: Time
        enabled: root.running
        function onSecondsChanged(): void {
            root.elapsed++;
        }
    }
}
