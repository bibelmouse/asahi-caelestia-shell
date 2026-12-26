pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Config

Singleton {
    id: root

    readonly property alias choices: apps

    FileView {
        id: file

        path: Quickshell.env("XDG_CONFIG_HOME") + "/caelestia/default-apps.json"
        blockLoading: true
        printErrors: false
        adapter: JsonAdapter {
            id: apps

            property list<string> browser: ["/usr/bin/xdg-open", "https://asahilinux.org/"]
            property list<string> editor: ["/usr/bin/kitty", "/usr/bin/nano"]
        }
        onAdapterUpdated: file.writeAdapter()
    }

    IpcHandler {
        target: "defaultApps"

        function launch(role: string): void {
            const command = ({
                terminal: GlobalConfig.general.apps.terminal,
                explorer: GlobalConfig.general.apps.explorer,
                audio: GlobalConfig.general.apps.audio,
                playback: GlobalConfig.general.apps.playback,
                browser: root.choices.browser,
                editor: root.choices.editor
            })[role];
            if (command?.length) {
                const helper = Quickshell.env("XDG_CONFIG_HOME") + "/caelestia/desktop-language.py";
                Quickshell.execDetached(["/usr/bin/python", helper, "run", ...command]);
            }
        }
    }
}
