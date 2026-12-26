pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n
import qs.services
import qs.modules.launcher.services

Singleton {
    id: root

    property bool busy: false
    readonly property bool locked: !!PowerPolicy.session?.locked || !!PowerPolicy.session?.secure
    readonly property string rotationMode: pendingSchedule?.mode ?? activeSchedule?.mode ?? state.mode
    readonly property int rotationMinutes: pendingSchedule?.minutes ?? activeSchedule?.minutes ?? state.minutes
    property var state: ({ presets: [], mode: "off", minutes: 30, nextAt: 0, last: "" })
    property var presets: []
    property var pendingSchedule: null
    property var activeSchedule: null
    property var queuedCommands: []
    property double now: Date.now()
    property list<string> library
    property bool cachedLibrary: false
    property string error
    property string imported
    property var installed: []
    property string action
    property string rotationError
    readonly property string helper: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config")
        + "/caelestia/appearance-presets.py"
    signal completed(string command, bool success)
    onStateChanged: startRotation()

    function text(ru: string, en: string): string {
        return Tr.language === "ru_RU" ? ru : en;
    }

    function run(command: string, args: list<string>): void {
        if (busy) {
            queuedCommands = [...queuedCommands, { command, args }];
            return;
        }
        busy = true;
        error = "";
        imported = "";
        action = command;
        process.command = ["/usr/bin/timeout", "--kill-after=3s", "45s", "/usr/bin/python",
            helper, command, ...args];
        process.running = true;
    }

    function setSchedule(mode: string, minutes: int): void {
        pendingSchedule = { mode, minutes };
        editDelay.restart();
    }

    function flush(): void {
        if (busy)
            return;
        if (pendingSchedule && !editDelay.running) {
            activeSchedule = pendingSchedule;
            pendingSchedule = null;
            run("schedule", [activeSchedule.mode, String(activeSchedule.minutes)]);
        } else if (queuedCommands.length) {
            const next = queuedCommands[0];
            queuedCommands = queuedCommands.slice(1);
            run(next.command, next.args);
        }
    }

    function startRotation(): void {
        if (state.mode !== "off" && state.presets.length && !rotation.running && !rotationRetry.running)
            rotation.running = true;
        if (state.mode === "off")
            rotationError = "";
    }

    FileView {
        id: scheduleFile

        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state")
            + "/caelestia/appearance-presets.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.readSchedule(text())
    }

    function readSchedule(contents: string): void {
        try {
            const current = JSON.parse(contents);
            if (JSON.stringify(root.presets) !== JSON.stringify(current.presets))
                root.presets = current.presets;
            root.state = current;
        } catch (error) {
            console.warn("Could not read the appearance schedule", error);
        }
    }

    Process {
        id: process

        stdout: StdioCollector { id: result }
        onExited: exitCode => {
            try {
                if (exitCode !== 0)
                    throw new Error("appearance process");
                const data = JSON.parse(result.text.trim().split("\n").pop());
                root.readSchedule(JSON.stringify(data.state));
                root.error = data.error ?? "";
                if (root.error === "This palette is used by a saved preset.")
                    root.error = root.text("Палитра используется в сохранённом пресете.", root.error);
                else if (root.error === "Could not apply the downloaded palette.")
                    root.error = root.text("Палитра установлена. Применить её не удалось.", root.error);
                if (data.library) {
                    root.library = data.library;
                    root.cachedLibrary = data.cached;
                }
                if (data.imported) {
                    root.imported = data.imported;
                }
                if (data.installed)
                    root.installed = data.installed;
                if (data.imported || data.removed)
                    Schemes.refreshCatalogue();
            } catch (_) {
                root.error = root.text("Не удалось выполнить операцию.", "Could not complete the operation.");
            }
            root.activeSchedule = null;
            root.busy = false;
            root.completed(root.action, !root.error);
            Qt.callLater(root.flush);
        }
    }

    Process {
        id: rotation

        command: ["/usr/bin/python", root.helper, "wait-tick"]
        stdout: SplitParser {
            onRead: line => {
                root.now = Date.now();
                try {
                    const reply = JSON.parse(line);
                    root.rotationError = reply.state ? reply.error || ""
                        : root.text("Не удалось сменить пресет.", "Could not rotate the preset.");
                } catch (_) {
                    root.rotationError = root.text("Не удалось сменить пресет.", "Could not rotate the preset.");
                }
                scheduleFile.reload();
            }
        }
        onExited: code => {
            if (code !== 0)
                root.rotationError = root.text("Не удалось сменить пресет.", "Could not rotate the preset.");
            scheduleFile.reload();
            rotationRetry.restart();
        }
    }

    Timer {
        id: rotationRetry

        interval: 2000
        onTriggered: root.startRotation()
    }

    Timer {
        id: editDelay

        interval: 220
        onTriggered: root.flush()
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.now = Date.now()
    }

    IpcHandler {
        target: "appearancePresets"

        function status(): string {
            return JSON.stringify({ mode: root.state.mode, nextAt: root.state.nextAt,
                locked: root.locked, busy: root.busy, last: root.state.last });
        }
    }
}
