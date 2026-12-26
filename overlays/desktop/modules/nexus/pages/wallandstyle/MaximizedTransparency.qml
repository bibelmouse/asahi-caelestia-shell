pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n
import qs.modules.nexus.common

ToggleRow {
    id: root

    property bool saving: false
    property bool requested: true
    text: Tr.language === "ru_RU" ? "Прозрачность развёрнутых окон" : "Transparency for maximized windows"
    checked: preference.text().trim() !== "off"
    enabled: !saving && !apply.running
    onToggled: {
        requested = checked;
        saving = true;
        preference.setText(requested ? "on\n" : "off\n");
    }

    FileView {
        id: preference

        path: Quickshell.env("XDG_CONFIG_HOME") + "/caelestia/maximized-transparency"
        blockLoading: true
        printErrors: false
        onSaved: {
            apply.command = ["/usr/bin/hyprctl", "eval",
                "asahi_set_maximized_transparency(" + root.requested + ")"];
            apply.running = true;
            root.saving = false;
        }
        onSaveFailed: {
            console.warn("Could not save maximized transparency");
            reload();
            root.saving = false;
        }
    }

    Process {
        id: apply

        onExited: code => {
            if (code !== 0)
                console.warn("Could not apply maximized transparency");
        }
    }
}
