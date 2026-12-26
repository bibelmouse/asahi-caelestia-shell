pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland as Wayland
import Quickshell.Services.UPower
import Caelestia.Config
import Caelestia.Services
import qs.services
import "PowerTimers.js" as Schedule

Singleton {
    id: root

    property var session: null
    readonly property bool testMode: Quickshell.env("ASAHI_POWER_TEST") === "1"
    property bool controlsReady: testMode
    property bool lidClosed: false
    property bool blank: false
    readonly property bool dark: blank
    property bool outputOff: false
    property int restoreAttempts: 0
    property int lidRevision: 0
    property double idleSince: 0
    property double idleBlankSince: 0
    property double lidSince: 0
    property double keySince: 0
    property double pendingSince: 0
    property bool watchTouchBar: false
    property bool idleStartedLocked: false
    property bool sleepAttempted: false
    property string pendingSleep
    property string mode

    readonly property alias settings: values
    readonly property bool mediaPlaying: Players.list.some(player => player.isPlaying)
    readonly property bool mediaProtected: GlobalConfig.general.idle.inhibitWhenAudio
        && (mediaPlaying || (activity.isIdle && !applicationIdle.isIdle))
    readonly property bool keepAwake: IdleInhibitor.enabled || (GlobalConfig.general.idle.inhibitWhenCharging && !UPower.onBattery)
    readonly property bool watchLidAudio: controlsReady && !testMode && (lidClosed || audioUpdate.restorePending)

    // Keep Awake blocks sleep decisions here. Its upstream Wayland inhibitor
    // is disabled by the desktop overlay so app inhibitors still work independently.
    onKeepAwakeChanged: Qt.callLater(evaluate)
    onMediaProtectedChanged: {
        if (idleSince)
            idleSince = Date.now();
        Qt.callLater(evaluate);
    }

    FileView {
        id: file

        path: Quickshell.env("XDG_CONFIG_HOME") + "/caelestia/power.json"
        blockLoading: true
        printErrors: false
        adapter: JsonAdapter {
            id: values

            property bool screenOff: true
            property bool idleLock: false
            property bool autoSleep: true
            property bool lidSleep: true
            property int screenSeconds: 300
            property int lockSeconds: 600
            property int sleepSeconds: 600
            property int lidSeconds: 30
        }
        onAdapterUpdated: {
            saveSettings.restart();
            Qt.callLater(root.evaluate);
        }
    }

    Timer {
        id: saveSettings

        interval: 180
        onTriggered: file.writeAdapter()
    }

    Process {
        id: owner

        stdinEnabled: true
        running: !!root.session && !root.testMode
        command: ["/usr/bin/systemd-inhibit", "--no-ask-password",
            "--what=handle-power-key:handle-lid-switch", "--mode=block",
            "--who=Caelestia", "--why=Power button and lid timers",
            "/usr/bin/sh", "-c", "echo ready; exec /usr/bin/cat"]
        stdout: SplitParser {
            onRead: line => {
                root.controlsReady = line === "ready";
                if (root.controlsReady)
                    root.syncLid();
            }
        }
        onExited: root.controlsReady = false
    }

    function syncLid(): void {
        if (probe.running || testMode)
            return;
        probe.revision = lidRevision;
        probe.running = true;
    }

    Process {
        id: probe

        property int revision
        command: ["/usr/bin/busctl", "--timeout=2", "get-property", "org.freedesktop.login1",
            "/org/freedesktop/login1", "org.freedesktop.login1.Manager", "LidClosed"]
        stdout: StdioCollector { id: state }
        onExited: code => {
            if (code !== 0 || revision !== root.lidRevision)
                return;
            const closed = state.text.trim() === "b true";
            if (root.lidClosed === closed)
                root.syncLidAudio();
            else
                root.setLid(closed);
            if (!root.lidClosed && !root.blank)
                root.display(false, true);
        }
    }

    function syncLidAudio(): void {
        if (!controlsReady || testMode)
            return;
        if (audioUpdate.running) {
            audioUpdate.queued = true;
            return;
        }
        audioUpdate.queued = false;
        audioUpdate.command = ["/usr/bin/python", Quickshell.env("XDG_CONFIG_HOME") + "/caelestia/lid-audio.py",
            lidClosed ? "mute" : "restore"];
        audioUpdate.running = true;
    }

    Process {
        id: audioUpdate

        property bool queued: false
        property bool restorePending: false
        property int retries: 0
        stdout: StdioCollector { id: audioResult }
        onExited: code => {
            if (code === 0) {
                restorePending = audioResult.text.trim() === "pending";
                retries = 0;
            } else if (++retries <= 3) {
                audioRetry.restart();
            } else {
                console.warn("Could not update audio outputs for the lid");
            }
            if (queued)
                Qt.callLater(root.syncLidAudio);
        }
    }

    Process {
        id: audioEvents

        running: root.watchLidAudio
        command: ["/usr/bin/env", "LC_ALL=C", "/usr/bin/pactl", "subscribe"]
        stdout: SplitParser {
            onRead: line => {
                if (/^Event '(new|change)' on sink #/.test(line))
                    root.syncLidAudio();
            }
        }
        onExited: if (root.watchLidAudio) audioRetry.restart()
    }

    Timer {
        id: audioRetry

        interval: 600
        onTriggered: {
            root.syncLidAudio();
            if (root.watchLidAudio && !audioEvents.running)
                audioEvents.running = true;
        }
    }

    function display(off: bool, force: bool): void {
        if (!force && blank === off)
            return;
        if (off !== blank) {
            watchTouchBar = off && !lidClosed && !testMode;
            if (watchTouchBar)
                endTouchBarWatch.restart();
        }
        blank = off;
        if (testMode) {
            outputOff = off;
            return;
        }
        if (!output.running) {
            output.requested = off;
            output.command = ["/usr/bin/bash", Quickshell.env("XDG_CONFIG_HOME") + "/caelestia/panel-power.sh", off ? "off" : "on"];
            output.running = true;
        }
    }

    Process {
        id: output

        property bool requested
        onExited: code => {
            root.outputOff = requested && code === 0;
            if (code === 0)
                root.restoreAttempts = 0;
            else
                console.warn("Could not change panel power");
            if (requested !== root.blank)
                root.display(root.blank, true);
            else if (code !== 0 && !requested && ++root.restoreAttempts <= 3)
                retry.restart();
            Qt.callLater(root.evaluate);
        }
    }

    Timer {
        id: retry

        interval: 450
        onTriggered: if (!root.blank) root.display(false, true)
    }

    FileView {
        id: touchBar

        path: root.watchTouchBar ? "/sys/class/backlight/228600000.dsi.0/actual_brightness" : ""
        printErrors: false
        onLoaded: {
            if (root.watchTouchBar && root.outputOff && !output.running && Number(text().trim()) > 0)
                keepTouchBarDark.running = true;
        }
    }

    Process {
        id: keepTouchBarDark

        command: ["/usr/bin/bash", Quickshell.env("XDG_CONFIG_HOME") + "/caelestia/panel-power.sh", "touchbar-off"]
    }

    Timer {
        // tiny-dfr can switch to its dim level after the screen has gone dark.
        interval: 500
        repeat: true
        running: root.watchTouchBar && root.outputOff && !root.lidClosed
        onTriggered: touchBar.reload()
    }

    Timer {
        id: endTouchBarWatch

        interval: 65_000
        onTriggered: root.watchTouchBar = false
    }

    function newIdle(now: double): void {
        idleSince = now;
        idleBlankSince = 0;
        idleStartedLocked = !!session?.locked;
        if (!lidClosed && !keySince)
            sleepAttempted = false;
        Qt.callLater(evaluate);
    }

    function activityResumed(): void {
        idleSince = 0;
        keySince = 0;
        if (!lidClosed) {
            sleepAttempted = false;
            pendingSleep = "";
        }
        evaluate();
    }

    function setLid(closed: bool): void {
        if (lidClosed === closed)
            return;
        lidClosed = closed;
        lidSince = closed ? Date.now() : 0;
        keySince = 0;
        sleepAttempted = false;
        pendingSleep = "";
        if (activity.isIdle)
            newIdle(Date.now());
        evaluate();
        syncLidAudio();
    }

    function evaluate(): void {
        if (!session)
            return;
        const now = Date.now();
        const idle = idleSince ? now - idleSince : null;
        const lid = lidClosed && lidSince ? now - lidSince : null;
        const key = keySince ? now - keySince : null;
        const plan = Schedule.idleDeadlines(values, idleStartedLocked);
        const idleAllowed = idle !== null && !mediaProtected;
        const idleBlank = lid === null && key === null && idleAllowed && Schedule.isDue(idle, plan.screen);
        const reason = Schedule.sleepReason(key, lid, idle, values, idleStartedLocked, mediaProtected, keepAwake);
        const upcoming = [];

        if (lid !== null)
            mode = "lid";
        else if (key !== null)
            mode = "key";
        else
            mode = idleBlank || reason === "idle" ? "idle" : "";

        const shouldBlank = idleBlank || lid !== null || (key !== null && key >= 15000)
            || (!!reason && !sleepAttempted && session.secure);
        display(shouldBlank, false);

        idleBlankSince = idleBlank && outputOff && !output.running ? idleBlankSince || now : 0;
        const lockDelay = Schedule.idleLockRemaining(values, session.locked, idleBlankSince ? now - idleBlankSince : null);
        if (lockDelay !== null) {
            if (lockDelay <= 0)
                session.locked = true;
            else
                upcoming.push(lockDelay);
        }

        if (!reason || sleepAttempted) {
            pendingSleep = "";
        } else {
            if (pendingSleep !== reason) {
                pendingSleep = reason;
                pendingSince = now;
                session.locked = true;
            }
            if (session.secure && outputOff && !output.running) {
                sleepAttempted = true;
                pendingSleep = "";
                if (testMode)
                    console.info("Power test would suspend:", reason);
                else
                    SessionManager.suspend();
            } else if (now - pendingSince >= 5000) {
                console.warn("Suspend cancelled: session lock or panel is not ready");
                sleepAttempted = true;
                pendingSleep = "";
                Qt.callLater(evaluate);
            } else {
                upcoming.push(pendingSince + 5000 - now);
            }
        }
        if (lid !== null) {
            if (values.lidSleep && !sleepAttempted && !pendingSleep)
                upcoming.push(values.lidSeconds * 1000 - lid);
        } else if (key !== null) {
            upcoming.push(15000 - key);
            if (!sleepAttempted && !pendingSleep)
                upcoming.push(30000 - key);
        } else if (idleAllowed) {
            if (plan.screen !== null)
                upcoming.push(plan.screen - idle);
            if (plan.sleep !== null && !keepAwake && !sleepAttempted && !pendingSleep)
                upcoming.push(plan.sleep - idle);
        }
        nextCheck.stop();
        const delay = Math.min(...upcoming.filter(ms => ms > 0));
        if (Number.isFinite(delay)) {
            nextCheck.interval = Math.max(10, Math.ceil(delay));
            nextCheck.start();
        }
    }

    Timer {
        id: nextCheck

        onTriggered: root.evaluate()
    }

    Wayland.IdleMonitor {
        id: activity

        enabled: !!root.session
        respectInhibitors: false
        timeout: 0.1
        onIsIdleChanged: {
            if (isIdle)
                root.newIdle(Date.now());
            else
                root.activityResumed();
        }
    }

    Wayland.IdleMonitor {
        id: applicationIdle

        enabled: !!root.session
        respectInhibitors: true
        timeout: activity.timeout
    }

    Connections {
        target: root.session

        function onSecureChanged(): void { Qt.callLater(root.evaluate); }
        function onLockedChanged(): void {
            if (!root.session.locked && !root.lidClosed)
                root.activityResumed();
        }
    }

    Connections {
        target: SessionManager

        function onResumed(): void {
            root.activityResumed();
            root.syncLid();
        }

        function onAboutToSleep(): void {
            if (root.session)
                root.session.locked = true;
        }
    }

    IpcHandler {
        target: "asahiPower"

        function key(): void {
            if (!root.controlsReady || root.lidClosed || !root.session)
                return;
            root.keySince = Date.now();
            root.sleepAttempted = false;
            root.pendingSleep = "";
            if (root.session.requestLock)
                root.session.requestLock();
            else
                root.session.locked = true;
            root.evaluate();
        }

        function lid(closed: bool): void {
            root.lidRevision++;
            if (root.controlsReady)
                root.setLid(closed);
        }

        function status(): string {
            return JSON.stringify({ ready: root.controlsReady, lid: root.lidClosed, mode: root.mode, blank: root.blank });
        }
    }
}
