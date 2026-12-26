pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

Scope {
    id: root

    required property bool locked
    readonly property string instance: Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")

    Process {
        id: backend

        property bool requested: false

        function synchronize(): void {
            if (running || requested === CursorEffectsSettings.enabled || !root.instance)
                return;
            requested = CursorEffectsSettings.enabled;
            command = ["/usr/bin/bash", CursorEffectsSettings.directory + "/cursor-effects-backend.sh", requested ? "enable" : "disable"];
            running = true;
        }

        onExited: exitCode => {
            CursorEffectsSettings.backendFailed = requested && exitCode !== 0;
            synchronize();
        }
    }

    Connections {
        target: CursorEffectsSettings

        function onEnabledChanged(): void {
            backend.synchronize();
        }
    }

    Component.onCompleted: backend.synchronize()

    Process {
        id: greeterTheme

        property string published: ""
        readonly property string options: CursorEffectsSettings.enabled && CursorEffectsSettings.customCursor
            ? CursorEffectsSettings.themeOptions : "off"

        function synchronize(): void {
            if (running || options === published)
                return;
            published = options;
            command = ["/usr/bin/bash", CursorEffectsSettings.directory + "/cursor-effects-backend.sh", "publish-greeter", ...options.split(" ")];
            running = true;
        }

        onOptionsChanged: greeterDelay.restart()
        onExited: synchronize()
    }

    Timer {
        id: greeterDelay

        interval: 180
        onTriggered: greeterTheme.synchronize()
        Component.onCompleted: start()
    }

    Loader {
        active: CursorEffectsSettings.enabled && !CursorEffectsSettings.backendFailed && root.instance.length > 0

        sourceComponent: Scope {
            id: effects

            signal clicked(real x, real y)
            property bool positionKnown: false
            property real centerX: 0
            property real centerY: 0

            SocketServer {
                active: true
                path: Quickshell.env("XDG_RUNTIME_DIR") + "/hypr/" + root.instance + "/.cursorfx"

                handler: Component {
                    Socket {
                        id: connection

                        readonly property string nativeOptions: CursorEffectsSettings.nativeOptions

                        function synchronize(): void {
                            if (connected) {
                                optionsDelay.stop();
                                write(nativeOptions + "\n");
                            }
                        }

                        onConnectedChanged: {
                            if (connected)
                                synchronize();
                            else
                                effects.positionKnown = false;
                        }
                        onNativeOptionsChanged: {
                            if (nativeOptions === "pointer off")
                                synchronize();
                            else
                                optionsDelay.restart();
                        }
                        Component.onCompleted: synchronize()

                        readonly property Timer optionsTimer: Timer {
                            id: optionsDelay

                            interval: 80
                            onTriggered: connection.synchronize()
                        }

                        parser: SplitParser {
                            onRead: message => {
                                const parts = message.split(" ");
                                if (parts[0] === "T") {
                                    CursorEffectsSettings.themeFailed = parts[1] !== "1";
                                    return;
                                }
                                if (![3, 5, 6].includes(parts.length) || (parts[0] !== "M" && parts[0] !== "C"))
                                    return;
                                const x = Number(parts[1]) / 1000;
                                const y = Number(parts[2]) / 1000;
                                const offsetX = parts.length >= 5 ? Number(parts[3]) / 1000 : 0;
                                const offsetY = parts.length >= 5 ? Number(parts[4]) / 1000 : 0;
                                if (Number.isFinite(x) && Number.isFinite(y) && Number.isFinite(offsetX) && Number.isFinite(offsetY)) {
                                    effects.centerX = x + offsetX;
                                    effects.centerY = y + offsetY;
                                    effects.positionKnown = parts.length < 6 || parts[5] === "1";
                                    if (parts[0] === "C" && effects.positionKnown && !root.locked)
                                        effects.clicked(x, y);
                                }
                            }
                        }
                    }
                }
            }

            Variants {
                model: Quickshell.screens

                CursorEffectsOverlay {
                    id: overlay

                    required property ShellScreen modelData
                    display: modelData
                    effectsActive: effects.positionKnown && !root.locked
                    centerX: effects.centerX
                    centerY: effects.centerY

                    Connections {
                        target: effects

                        function onClicked(x: real, y: real): void {
                            overlay.rippleAt(x, y);
                        }
                    }
                }
            }
        }
    }
}
