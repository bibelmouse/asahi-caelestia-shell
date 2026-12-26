pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.modules.nexus.common
import qs.services

PageBase {
    id: root

    title: DesktopInput.text("Сочетания клавиш", "Keyboard shortcuts")
    property string selectedAction
    property string editing
    property string query
    property bool confirmReset
    readonly property var actions: DesktopInput.data.actions
    readonly property var selected: actions.find(action => action.id === selectedAction)
    readonly property bool hasOverrides: Object.keys(DesktopInput.data.settings.overrides ?? {}).length > 0
    readonly property var visibleBinds: {
        const query = root.query.trim().toLowerCase();
        return DesktopInput.data.binds.filter(row => [row.shortcut, DesktopInput.label(row.description), row.submap]
            .some(value => value.toLowerCase().includes(query)));
    }
    Component.onCompleted: DesktopInput.run("get", [])

    pinnedControls: ColumnLayout {
        spacing: Tokens.spacing.extraSmall

        NexusSearchField {
            placeholderText: DesktopInput.text("Поиск по клавише или действию", "Find a key or action")
            onTextChanged: {
                root.editing = "";
                root.query = text;
            }
        }

        RowButton {
            first: true
            last: true
            icon: "keyboard_command_key"
            trailingIcon: "expand_more"
            text: root.selected ? DesktopInput.label(root.selected.label)
                : DesktopInput.text("Выбрать действие", "Choose an action")
            disabled: DesktopInput.busy || !root.actions.length
            onClicked: {
                root.editing = "";
                actionPicker.open();
            }
        }

        RowButton {
            visible: !!root.selected && root.editing !== "new"
            first: true
            last: true
            icon: "add"
            text: DesktopInput.text("Назначить клавиши", "Assign keys")
            disabled: DesktopInput.busy
            onClicked: root.editing = "new"
        }

        Loader {
            Layout.fillWidth: true
            active: root.editing === "new"
            visible: active
            sourceComponent: Recorder {
                add: true
                onSaved: chord => DesktopInput.run("bind", [root.selectedAction, chord])
            }
        }
    }

    readonly property NexusPopup actionPicker: NexusPopup {
        id: actionPicker

        closePolicy: Controls.Popup.CloseOnEscape | Controls.Popup.CloseOnPressOutside
        onOpened: {
            options.currentIndex = Math.max(0, root.actions.findIndex(action => action.id === root.selectedAction));
            options.positionViewAtIndex(options.currentIndex, ListView.Contain);
            options.forceActiveFocus();
        }

        contentItem: ColumnLayout {
            spacing: Tokens.spacing.small

            StyledText {
                Layout.fillWidth: true
                text: DesktopInput.text("Выбрать действие", "Choose an action")
                font: Tokens.font.title.medium
            }

            ListView {
                id: options

                Layout.fillWidth: true
                implicitHeight: Math.min(344, Math.max(84, (actionPicker.parent?.height ?? 480) - 112))
                clip: true
                reuseItems: true
                boundsBehavior: Flickable.StopAtBounds
                keyNavigationEnabled: true
                keyNavigationWraps: true
                model: actionPicker.visible ? root.actions : []
                spacing: Tokens.spacing.extraSmall

                function select(action: string): void {
                    root.selectedAction = action;
                    actionPicker.close();
                }

                Keys.onReturnPressed: if (currentIndex >= 0) select(root.actions[currentIndex].id)
                Keys.onEnterPressed: if (currentIndex >= 0) select(root.actions[currentIndex].id)
                Keys.onEscapePressed: actionPicker.close()

                Controls.ScrollBar.vertical: Controls.ScrollBar {
                    policy: Controls.ScrollBar.AsNeeded
                }

                delegate: RowButton {
                    required property var modelData
                    required property int index

                    width: options.width - 12
                    text: DesktopInput.label(modelData.label)
                    trailingIcon: root.selectedAction === modelData.id ? "check" : ""
                    color: options.activeFocus && options.currentIndex === index
                        ? Colours.tPalette.m3surfaceContainerHighest : Colours.tPalette.m3surfaceContainer
                    onClicked: options.select(modelData.id)
                }
            }
        }
    }

    scrollContent: ListView {
        id: shortcuts

        model: root.visibleBinds
        clip: true
        reuseItems: true
        cacheBuffer: 144
        topMargin: Tokens.padding.large
        bottomMargin: Tokens.padding.extraLarge
        spacing: Tokens.spacing.extraSmall
        boundsMovement: Flickable.StopAtBounds

        Controls.ScrollBar.vertical: Controls.ScrollBar {}

        header: ColumnLayout {
            x: (shortcuts.width - width) / 2
            width: root.cappedWidth
            spacing: Tokens.spacing.extraSmall

            Connections {
                target: DesktopInput
                function onChanged(): void {
                    root.editing = "";
                    root.confirmReset = false;
                }
            }

            StyledText {
                Layout.fillWidth: true
                visible: !!DesktopInput.error && !root.editing
                text: DesktopInput.error
                color: Colours.palette.m3error
                wrapMode: Text.Wrap
            }

            SectionHeader { text: DesktopInput.text("Действующие сочетания", "Active shortcuts") }

            RowButton {
                visible: root.hasOverrides && !root.confirmReset
                icon: "restart_alt"
                text: DesktopInput.text("Сбросить изменённые сочетания", "Reset modified shortcuts")
                onClicked: {
                    root.editing = "";
                    root.confirmReset = true;
                }
            }

            RowLayout {
                Layout.fillWidth: true
                visible: root.confirmReset
                StyledText {
                    Layout.fillWidth: true
                    text: DesktopInput.text("Вернуть исходные клавиши? Добавленные сочетания сохранятся.",
                        "Restore the original keys? Added shortcuts will be kept.")
                    wrapMode: Text.Wrap
                }
                TextButton {
                    text: DesktopInput.text("Отмена", "Cancel")
                    onClicked: root.confirmReset = false
                }
                IconTextButton {
                    icon: "restart_alt"
                    text: DesktopInput.text("Сбросить", "Reset")
                    disabled: DesktopInput.busy
                    onClicked: DesktopInput.run("reset-all", [])
                }
            }

        }

        delegate: ColumnLayout {
            id: row
            required property var modelData

            x: (shortcuts.width - width) / 2
            width: root.cappedWidth
            spacing: Tokens.spacing.extraSmall
            ListView.onPooled: if (root.editing === modelData.id) root.editing = ""

            RowLayout {
                Layout.fillWidth: true
                InfoRow {
                    label: DesktopInput.label(row.modelData.description)
                    value: row.modelData.shortcut
                    subtext: row.modelData.submap
                }
                IconButton {
                    visible: row.modelData.editable
                    icon: "edit"
                    Accessible.name: DesktopInput.text("Изменить сочетание", "Edit shortcut")
                    disabled: DesktopInput.busy
                    onClicked: root.editing = row.modelData.id
                }
                IconButton {
                    visible: row.modelData.changed
                    icon: "restart_alt"
                    Accessible.name: DesktopInput.text("Вернуть исходное сочетание", "Restore original shortcut")
                    disabled: DesktopInput.busy
                    onClicked: DesktopInput.run("reset", [row.modelData.id])
                }
                IconButton {
                    visible: row.modelData.added
                    icon: "delete"
                    Accessible.name: DesktopInput.text("Удалить сочетание", "Remove shortcut")
                    disabled: DesktopInput.busy
                    onClicked: DesktopInput.run("unbind", [row.modelData.id])
                }
            }

            Loader {
                Layout.fillWidth: true
                active: row.modelData.editable && root.editing === row.modelData.id
                visible: active
                sourceComponent: Recorder {
                    onSaved: chord => DesktopInput.run("edit", [row.modelData.id, chord])
                }
            }
        }
    }

    component Recorder: FocusScope {
        id: recorder

        property bool add
        property string chord
        property string caption
        property var heldModifiers: ({})
        property int modifierTap
        readonly property var rightModifiers: ({
            62: ["Shift_R", "Right Shift", "Правый Shift", Qt.ShiftModifier],
            105: ["Control_R", "Right Ctrl", "Правый Ctrl", Qt.ControlModifier],
            108: ["Alt_R", "Right Alt", "Правый Alt", Qt.AltModifier],
            134: ["Super_R", "Right Super", "Правый Super", Qt.MetaModifier]
        })
        signal saved(string chord)
        implicitHeight: body.implicitHeight
        Component.onCompleted: Qt.callLater(forceActiveFocus)

        ShortcutInhibitor {
            id: inhibitor

            window: recorder.QsWindow.window
            enabled: recorder.activeFocus && !recorder.chord && window !== null
            onCancelled: root.editing = ""
        }

        Timer {
            interval: 15000
            running: recorder.activeFocus && !recorder.chord
            onTriggered: root.editing = ""
        }

        Keys.onShortcutOverride: event => { event.accepted = true; }
        Keys.onReleased: event => {
            if (!event.isAutoRepeat && modifierTap === event.nativeScanCode && !chord && inhibitor.active) {
                const side = rightModifiers[modifierTap];
                chord = side[0];
                caption = DesktopInput.text(side[2], side[1]);
            }
            delete heldModifiers[event.nativeScanCode];
            modifierTap = 0;
        }
        Keys.onPressed: event => {
            event.accepted = true;
            if (event.key === Qt.Key_Escape) {
                root.editing = "";
                return;
            }
            if (!inhibitor.active || event.isAutoRepeat || !event.nativeScanCode || recorder.chord)
                return;
            const side = rightModifiers[event.nativeScanCode];
            if (side) {
                modifierTap = Object.keys(heldModifiers).length === 0 && !(event.modifiers & ~side[3])
                    ? event.nativeScanCode : 0;
                heldModifiers[event.nativeScanCode] = side;
                return;
            }
            modifierTap = 0;
            if ([Qt.Key_Control, Qt.Key_Shift, Qt.Key_Alt, Qt.Key_Meta,
                    Qt.Key_AltGr, Qt.Key_Super_L, Qt.Key_Super_R].includes(event.key))
                return;
            const modifiers = [];
            const modifierCaptions = [];
            for (const [generic, mask] of [["Super", Qt.MetaModifier], ["Ctrl", Qt.ControlModifier],
                    ["Alt", Qt.AltModifier], ["Shift", Qt.ShiftModifier]]) {
                const right = Object.values(heldModifiers).find(item => item[3] === mask);
                if (right || event.modifiers & mask) {
                    modifiers.push(right ? right[0] : generic);
                    modifierCaptions.push(right ? DesktopInput.text(right[2], right[1]) : generic);
                }
            }
            const names = { [Qt.Key_Space]: "Space", [Qt.Key_Return]: "Enter", [Qt.Key_Tab]: "Tab",
                [Qt.Key_Backspace]: "Backspace", [Qt.Key_Delete]: "Delete", [Qt.Key_Insert]: "Insert",
                [Qt.Key_Left]: "←", [Qt.Key_Up]: "↑", [Qt.Key_Right]: "→", [Qt.Key_Down]: "↓" };
            const text = event.text.trim();
            const printable = text && text.charCodeAt(0) >= 32 ? text
                : event.key >= 32 && event.key <= 0x10ffff ? String.fromCodePoint(event.key) : "";
            const key = event.nativeScanCode === 472 ? "Fn" : names[event.key] ?? (event.key >= Qt.Key_F1 && event.key <= Qt.Key_F35
                ? "F" + (event.key - Qt.Key_F1 + 1) : printable ? printable.toUpperCase()
                    : DesktopInput.text("Клавиша %1", "Key %1").arg(event.nativeScanCode));
            recorder.caption = [...modifierCaptions, key].join(" + ");
            recorder.chord = [...modifiers, "code:" + event.nativeScanCode].join(" + ");
        }

        ColumnLayout {
            id: body

            width: parent.width
            RowLayout {
                Layout.fillWidth: true

                RowButton {
                    first: true
                    last: true
                    icon: "keyboard"
                    text: recorder.caption || (recorder.activeFocus
                        ? DesktopInput.text("Нажмите клавиши · Esc — отмена", "Press keys · Esc to cancel")
                        : DesktopInput.text("Записать сочетание", "Record shortcut"))
                    onClicked: {
                        recorder.chord = "";
                        recorder.caption = "";
                        recorder.heldModifiers = {};
                        recorder.modifierTap = 0;
                        recorder.forceActiveFocus();
                    }
                }
                IconTextButton {
                    icon: recorder.add ? "add" : "check"
                    text: recorder.add ? DesktopInput.text("Добавить", "Add") : DesktopInput.text("Сохранить", "Save")
                    disabled: DesktopInput.busy || !recorder.chord
                    onClicked: recorder.saved(recorder.chord)
                }
                IconButton {
                    icon: "close"
                    Accessible.name: DesktopInput.text("Отмена", "Cancel")
                    onClicked: root.editing = ""
                }
            }
            StyledText {
                Layout.fillWidth: true
                visible: !!DesktopInput.error
                text: DesktopInput.error
                color: Colours.palette.m3error
                wrapMode: Text.Wrap
            }
        }
    }
}
