pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n

Singleton {
    id: root

    readonly property string language: Tr.language

    Component.onCompleted: update.restart()
    onLanguageChanged: update.restart()

    Timer {
        id: update

        interval: 120
        onTriggered: {
            if (publisher.running)
                restart();
            else
                publisher.running = true;
        }
    }

    Process {
        id: publisher

        command: ["/usr/bin/python", Quickshell.env("XDG_CONFIG_HOME") + "/caelestia/desktop-language.py",
            "publish", root.language]
        onExited: code => {
            if (code !== 0)
                console.warn("Could not publish the session locale");
        }
    }
}
