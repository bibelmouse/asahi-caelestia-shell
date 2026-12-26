pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.services

Scope {
    id: root

    enum PamState { None, Error, MaxTries, Failed }

    required property WlSessionLock lock
    readonly property alias passwd: passwd
    readonly property QtObject fprint: noBiometrics
    readonly property QtObject howdy: noBiometrics

    property bool responseRequired: false
    property bool retryAvailable: false
    property bool launched: false
    property string buffer
    property string lockMessage
    property int state: Pam.None

    signal flashMsg

    function handleKey(event: KeyEvent): void {
        if (event.key === Qt.Key_Enter || event.key === Qt.Key_Return) {
            passwd.start();
        } else if (!responseRequired) {
            return;
        } else if (event.key === Qt.Key_Escape || (event.key === Qt.Key_Backspace && (event.modifiers & Qt.ControlModifier))) {
            buffer = "";
        } else if (event.key === Qt.Key_Backspace) {
            buffer = Array.from(buffer).slice(0, -1).join("");
        } else if (buffer.length + event.text.length <= 1024 && /^[^\x00-\x1F\x7F-\x9F]+$/.test(event.text)) {
            buffer += event.text;
        }
    }

    function handleStatus(status: string): void {
        switch (status) {
        case "password":
            responseRequired = true;
            break;
        case "denied":
            state = Pam.Failed;
            lockMessage = Qt.binding(() => LockStrings.denied);
            flashMsg();
            break;
        case "error":
            retryAvailable = true;
            state = Pam.Error;
            break;
        case "launched":
            launched = true;
            showWallpaper.start();
            break;
        case "unavailable":
            responseRequired = false;
            retryAvailable = false;
            state = Pam.Error;
            lockMessage = Qt.binding(() => LockStrings.unavailable);
            break;
        }
    }

    Timer {
        id: showWallpaper
        interval: 245
        onTriggered: {
            root.lock.locked = false;
            Qt.callLater(() => Qt.quit());
        }
    }

    QtObject {
        id: passwd

        readonly property bool active: greeter.running && !root.responseRequired && !root.retryAvailable
        readonly property string message: root.retryAvailable ? LockStrings.error : LockStrings.unavailable

        function start(): void {
            if (!greeter.running || root.launched || (!root.responseRequired && !root.retryAvailable))
                return;
            const response = root.retryAvailable ? "retry" : JSON.stringify(root.buffer);
            root.buffer = "";
            root.state = Pam.None;
            root.lockMessage = "";
            root.responseRequired = false;
            root.retryAvailable = false;
            greeter.write(response + "\n");
        }
    }

    QtObject {
        id: noBiometrics

        readonly property bool active: false
        readonly property bool available: false
        readonly property bool canAttempt: false
        readonly property int tries: 0
        readonly property int state: Pam.None
        readonly property string message: ""
    }

    Process {
        id: greeter

        command: ["/usr/bin/python", "-I", Quickshell.shellPath("greetd-session.py")]
        stdinEnabled: true
        running: true
        stdout: SplitParser {
            onRead: line => root.handleStatus(line)
        }
        onExited: Qt.callLater(() => {
            root.buffer = "";
            if (!root.launched)
                root.handleStatus("unavailable");
        })
    }
}
