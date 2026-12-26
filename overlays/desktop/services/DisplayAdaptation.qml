pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n
import Caelestia.Services

Singleton {
    id: root

    readonly property string directory: Quickshell.env("XDG_CONFIG_HOME") + "/caelestia"
    readonly property string helper: directory + "/ambient-brightness.py"
    readonly property bool russian: (Tr.language || Qt.locale().name).startsWith("ru")
    readonly property alias settings: values
    property real touchLux: -1
    property int touchClients: 0
    property bool ambientAvailable: false
    property bool nightAvailable: false
    property string ambientStatus: ""
    property int appliedTemperature: 6500
    property int requestedTemperature: 6500
    readonly property bool panelOn: !sleeping && PowerPolicy.controlsReady && !PowerPolicy.lidClosed && !PowerPolicy.blank && !PowerPolicy.outputOff
    readonly property int nightTarget: {
        if (!values.nightShift || !nightAvailable)
            return 6500;
        const weight = values.scheduled ? scheduleWeight(Time.hours * 60 + Time.minutes + Time.seconds / 60) : 1;
        return Math.round(6500 - 3300 * Math.max(0, Math.min(1, values.warmth)) * weight);
    }
    property real temperature: nightTarget

    function scheduleWeight(minute: real): real {
        const start = timeValue(values.start, 1320);
        const end = timeValue(values.end, 420);
        const length = (end - start + 1440) % 1440;
        const elapsed = (minute - start + 1440) % 1440;
        if (!length || elapsed >= length)
            return 0;
        const ramp = Math.min(15, length / 2);
        const t = Math.min(1, elapsed / ramp, (length - elapsed) / ramp);
        return t * t * (3 - 2 * t);
    }

    function timeValue(value: string, fallback: int): int {
        if (!/^(?:[01]\d|2[0-3]):[0-5]\d$/.test(value))
            return fallback;
        return Number(value.slice(0, 2)) * 60 + Number(value.slice(3));
    }

    function applyTemperature(): void {
        const next = Math.min(6500, Math.round(temperature / 25) * 25);
        if (!nightWorker.running || colourCommand.running || appliedTemperature === next)
            return;
        requestedTemperature = next;
        const params = next === 6500 ? ["identity"] : ["temperature", String(next)];
        colourCommand.exec(["hyprctl", "hyprsunset", ...params]);
    }

    readonly property var panel: Brightness.getMonitor("@PANEL@")
    property int sequence: 0
    property int manualEvents: 0
    property real targetLevel: -1
    property bool sleeping: false

    function push(level: real): void {
        if (!ambient.running || !panelOn)
            return;
        ambient.write(JSON.stringify({
            sequence: ++sequence, automatic: values.automatic && ambientAvailable,
            listen: touchClients > 0, level: level < 0 ? null : level
        }) + "\n");
    }

    function monitorReport(line: string): void {
        try {
            const report = JSON.parse(line);
            if (!panelOn || report.sequence !== sequence)
                return;
            touchLux = Number.isFinite(report.lux) ? report.lux : -1;
            ambientStatus = report.status;
            targetLevel = report.target;
            if (panel && Number.isFinite(report.level))
                panel.brightness = report.level;
        } catch (e) {
            console.warn("Display adaptation:", e);
        }
    }

    Connections {
        target: root.panel ?? null
        function onBrightnessRequested(level: real): void {
            root.manualEvents++;
            if (ambient.running && root.panelOn)
                root.push(level);
            else if (!root.sleeping && !PowerPolicy.blank && !PowerPolicy.lidClosed)
                Quickshell.execDetached(["/usr/bin/python", root.helper, "--set", String(level)]);
        }
    }

    Connections {
        target: SessionManager
        function onAboutToSleep(): void { root.sleeping = true; }
        function onResumed(): void { root.sleeping = false; }
    }

    Connections {
        target: values
        function onAutomaticChanged(): void { root.push(-1); }
    }

    onTouchClientsChanged: push(-1)
    onAmbientAvailableChanged: push(-1)

    Behavior on temperature {
        NumberAnimation {
            duration: 1800
            easing.type: Easing.InOutSine
        }
    }

    FileView {
        id: file
        path: root.directory + "/display-adaptation.json"
        blockLoading: true
        printErrors: false
        onAdapterUpdated: saveSettings.restart()

        JsonAdapter {
            id: values
            property bool automatic: false
            property bool nightShift: false
            property bool scheduled: true
            property real warmth: .67
            property string start: "22:00"
            property string end: "07:00"
        }
    }

    Timer {
        id: saveSettings
        interval: 180
        onTriggered: file.writeAdapter()
    }

    Process {
        running: true
        command: ["/usr/bin/python", root.helper, "--probe"]
        stdout: SplitParser {
            onRead: line => root.ambientAvailable = JSON.parse(line).available
        }
    }

    Process {
        running: true
        command: [root.directory + "/bin/hyprsunset", "--version"]
        onExited: exitCode => root.nightAvailable = exitCode === 0
    }

    Process {
        id: ambient
        readonly property bool wanted: root.panelOn && !!root.panel
        running: wanted
        stdinEnabled: true
        command: ["/usr/bin/python", root.helper]
        onStarted: {
            root.ambientStatus = values.automatic ? "waiting" : "";
            root.push(-1);
        }
        onExited: code => {
            root.touchLux = -1;
            root.ambientStatus = wanted && code !== 0 ? "error" : "";
            if (wanted)
                retry.restart();
        }
        stdout: SplitParser { onRead: line => root.monitorReport(line) }
    }

    Timer {
        id: retry
        interval: 2000
        onTriggered: {
            if (ambient.wanted && !ambient.running)
                ambient.running = Qt.binding(() => ambient.wanted);
        }
    }

    Process {
        id: nightWorker
        running: root.nightAvailable && (root.nightTarget < 6500 || root.temperature < 6490)
        command: [root.directory + "/bin/hyprsunset", "--identity"]
        onExited: root.appliedTemperature = 6500
    }

    Process {
        id: colourCommand
        stdout: StdioCollector { id: reply }
        onExited: code => {
            if (nightWorker.running && code === 0 && reply.text.trim() === "ok")
                root.appliedTemperature = root.requestedTemperature;
        }
    }

    Timer {
        interval: 250
        running: nightWorker.running
        repeat: true
        onTriggered: root.applyTemperature()
    }

    IpcHandler {
        target: "displayAdaptation"

        function automatic(enabled: bool): void { values.automatic = enabled; }
        function nightShift(enabled: bool): void { values.nightShift = enabled; }
        function schedule(enabled: bool): void { values.scheduled = enabled; }
        function status(): string {
            return JSON.stringify({
                ambient: root.ambientStatus,
                temperature: root.appliedTemperature,
                sensor: root.ambientAvailable, lux: root.touchLux,
                level: root.panel?.brightness, target: root.targetLevel,
                automatic: values.automatic, manualEvents: root.manualEvents,
                osd: root.panel ? ShellState.forScreen(root.panel.modelData)?.osd : false
            });
        }
    }
}
