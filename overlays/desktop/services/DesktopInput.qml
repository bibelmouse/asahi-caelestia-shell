pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n

Singleton {
    id: root

    property var data: ({ settings: { layouts: [], bindings: [] }, layouts: [], binds: [], actions: [] })
    property string error
    readonly property bool busy: process.running
    signal changed()

    function text(ru: string, en: string): string {
        return Tr.language === "ru_RU" ? ru : en;
    }

    function run(action: string, args: list<string>): void {
        if (busy)
            return;
        error = "";
        process.command = ["/usr/bin/python", Quickshell.env("XDG_CONFIG_HOME")
            + "/caelestia/desktop-input.py", action, ...args];
        process.running = true;
    }

    function label(value: string): string {
        if (Tr.language !== "ru_RU")
            return value;
        const translated = {
            "Next keyboard layout": "Следующая раскладка",
            "Open file manager": "Открыть файловый менеджер",
            "Open browser": "Открыть браузер",
            "Open editor": "Открыть редактор",
            "Open terminal": "Открыть терминал",
            "Open audio app": "Открыть приложение для звука",
            "Open media player": "Открыть проигрыватель",
            "Maximize or restore window": "Развернуть или восстановить окно",
            "Toggle fullscreen": "Полноэкранный режим",
            "Toggle floating window": "Плавающее окно",
            "Close window": "Закрыть окно",
            "Lua": "Действие Hyprland (Lua)"
        };
        return translated[value] ?? value;
    }

    Process {
        id: process

        stdout: StdioCollector { id: reply }
        onExited: code => {
            try {
                if (code !== 0)
                    throw new Error();
                const result = JSON.parse(reply.text);
                if (result.error) {
                    if (result.error === "already_bound")
                        root.error = root.text("Комбинация уже назначена.", "Shortcut already assigned.");
                    else if (result.error === "unsafe_key")
                        root.error = root.text("Выберите сочетание, функциональную клавишу или правый модификатор.",
                            "Choose a chord, a function key, or a right-hand modifier.");
                    else if (["invalid_key", "invalid_modifiers"].includes(result.error))
                        root.error = root.text("Не удалось распознать клавишу.", "Could not recognize the key.");
                    else
                        root.error = root.text("Не удалось применить настройки клавиатуры.", "Could not apply keyboard settings.");
                } else {
                    root.data = result;
                    if (process.command[2] !== "get")
                        root.changed();
                }
            } catch (_) {
                root.error = root.text("Не удалось прочитать настройки Hyprland.", "Could not read Hyprland settings.");
            }
        }
    }
}
