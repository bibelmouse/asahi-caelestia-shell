pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects

Window {
    id: win
    required property var scheme
    required property bool ru
    required property var library
    property var selected: []
    property var previous: []
    property var future: []
    property int filter: 0
    property bool listing: false
    property string errorText: ""
    property string placeLabel: ""
    readonly property color ink: scheme.onSurface ?? "#eceaf4"
    readonly property color soft: scheme.onSurfaceVariant ?? "#bcb9c9"
    readonly property color paper: scheme.surface ?? "#101015"
    readonly property color panel: scheme.surfaceContainer ?? "#1c1c23"
    readonly property color raised: scheme.surfaceContainerHigh ?? "#282832"
    readonly property color primary: scheme.primary ?? "#c1bbfa"
    readonly property color contrast: scheme.onPrimary ?? "#221e36"
    readonly property bool compact: width < 820
    readonly property string query: search.text.trim().toLowerCase()
    readonly property var entries: library.entries.filter(e =>
        (!filter || !e.kind || e.kind===filter) && e.name.toLowerCase().includes(win.query))
    readonly property var playable: entries.filter(e => e.kind!==0).map(e => e.path)
    onPlayableChanged: {
        if (selected.length) {
            const available = new Set(playable)
            selected = selected.filter(path => available.has(path))
        }
    }
    title: "Caelestia Media"
    width: Math.min(1150,Screen.width*.91); height: Math.min(760,Screen.height*.88)
    minimumWidth: 610; minimumHeight: 420
    visible: true; color: paper
    function t(en: string, ru: string): string {return win.ru ? ru : en}
    function resetGrid(): void {
        errorText = ""
        grid.currentIndex = entries.length ? 0 : -1
        grid.positionViewAtBeginning()
    }
    function browse(path: string, history: bool): bool {
        const old = library.folder
        if (!library.browse(path)) {
            errorText = t("Cannot open this folder","Не удалось открыть папку")
            return false
        }
        if (!history && library.folder !== old) { previous = previous.concat([old]); future=[] }
        selected=[]; search.clear(); resetGrid(); grid.forceActiveFocus()
        return true
    }
    function history(dir: int): void {
        const src = dir<0 ? previous : future
        if (!src.length) return
        const current = library.folder
        if (!browse(src[src.length-1], true)) return
        if (dir<0) { previous=previous.slice(0,-1); future=future.concat([current]) }
        else { future=future.slice(0,-1); previous=previous.concat([current]) }
    }
    function accept(paths: var, start: string): bool {
        if (!paths.length || !library.choose(paths,start)) {
            errorText = t("Choose readable local media files","Выберите доступные локальные медиафайлы")
            return false
        }
        close()
        return true
    }
    function openCurrent(): void {
        if (selected.length) accept(selected, "")
        else pick(entries[grid.currentIndex],false)
    }
    function dropped(paths: var): bool {
        if (!paths.every(path=>path.startsWith("file:") || path.startsWith("/"))) {
            win.errorText = win.t("Only local files can be opened","Можно открыть только локальные файлы")
            return false
        }
        if (paths.length===1 && library.isDirectory(paths[0])) return browse(paths[0],false)
        return accept(paths,"")
    }
    function pick(entry: var, multi: bool): void {
        if (!entry) return
        if (entry.kind===0) {browse(entry.path,false); return}
        errorText = ""
        if (multi || selected.length) {
            selected=selected.includes(entry.path) ? selected.filter(p=>p!==entry.path) : selected.concat([entry.path])
        } else accept(playable,entry.path)
    }
    function category(n: int): void {
        filter=n
        resetGrid()
        grid.forceActiveFocus()
    }
    Shortcut { sequence: "F2"; onActivated: win.listing=!win.listing }
    Shortcut { sequence: "F4"; onActivated: win.category(0) }
    Shortcut { sequence: "F5"; onActivated: win.category(1) }
    Shortcut { sequence: "F6"; onActivated: win.category(2) }
    Shortcut { sequence: "F7"; onActivated: win.category(3) }
    Shortcut { sequence: "Ctrl+F"; onActivated: {search.forceActiveFocus();search.selectAll()} }
    Shortcut { sequence: "Ctrl+L"; onActivated: {pathEdit.visible=true;pathEdit.text=win.library.folder;pathEdit.forceActiveFocus();pathEdit.selectAll()} }
    Shortcut { sequence: "Alt+Left"; onActivated: win.history(-1) }
    Shortcut { sequence: "Alt+Right"; onActivated: win.history(1) }
    Shortcut { sequence: "Alt+Up"; onActivated: win.browse(win.library.folder+"/..",false) }
    Shortcut { sequence: "Escape"; onActivated: {
        if (win.errorText) win.errorText=""
        else if (pathEdit.visible) {pathEdit.visible=false; grid.forceActiveFocus()}
        else if (search.text || search.activeFocus) {search.clear(); grid.forceActiveFocus()}
        else if (win.selected.length) win.selected=[]
        else win.close()
    }}
    component LabelText: Text {
        font { family: "Rubik"; pixelSize: 15 }
        color: win.ink; textFormat: Text.PlainText
        elide: Text.ElideRight; verticalAlignment: Text.AlignVCenter
    }
    component Symbol: Text {
        font { family: "Material Symbols Rounded"; pixelSize: 23 }
        color: win.soft; verticalAlignment: Text.AlignVCenter
        Accessible.ignored: true
    }
    component Capsule: AbstractButton {
        id: cap
        property string glyph
        property bool highlight: false
        property bool solid: false
        focusPolicy: Qt.StrongFocus
        implicitHeight: 38
        implicitWidth: Math.max(38, glyph && text ? content.implicitWidth+30 : text ? content.implicitWidth+28 : 38)
        opacity: enabled ? 1 : .35
        background: Rectangle {
            radius: height/2
            color: cap.highlight ? win.primary : cap.hovered || cap.down ? win.raised : cap.solid ? win.panel : "transparent"
            border.width: cap.visualFocus ? 2 : 0; border.color: cap.highlight ? win.contrast : win.ink
        }
        Row {
            id: content
            anchors.centerIn: parent; spacing: 8
            Symbol { visible: !!cap.glyph; text: cap.glyph; color: cap.highlight ? win.contrast : win.ink; height: cap.height }
            LabelText { visible: !!cap.text; text: cap.text; color: cap.highlight ? win.contrast : win.ink; height: cap.height; font.pixelSize:14 }
        }
        HoverHandler { cursorShape: Qt.PointingHandCursor }
    }

    Rectangle {
        id: sidebar
        anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
        width: win.compact ? 76 : 224
        color: win.panel
        Column {
            anchors { fill: parent; margins: 12 }
            spacing: 4
            Row {
                height: 74; spacing: 10; leftPadding: 6
                Image { width: 40; height: 40; anchors.verticalCenter: parent.verticalCenter; source: "caelestia-media.svg"; sourceSize: Qt.size(88,88) }
                LabelText { visible: !win.compact; height: parent.height; text: "Caelestia Media"; font.pixelSize: 18; font.weight: Font.DemiBold }
            }
            Repeater {
                model: win.library.places
                delegate: AbstractButton {
                    id: place
                    required property var modelData
                    readonly property bool here: modelData.path===win.library.folder
                    width: sidebar.width-24; height: Math.min(48,(win.height-116)/win.library.places.length-4)
                    Accessible.name: modelData.label
                    Accessible.selected: here
                    focusPolicy: Qt.StrongFocus
                    readonly property bool preview: win.compact && (hovered || visualFocus)
                    onPreviewChanged: {
                        if (preview) win.placeLabel = modelData.label
                        else if (win.placeLabel===modelData.label) win.placeLabel = ""
                    }
                    background: Rectangle {
                        radius: 15
                        color: place.here ? Qt.alpha(win.primary,.18) : place.hovered ? win.raised : "transparent"
                        border.width: place.visualFocus ? 2 : 0
                        border.color: win.ink
                    }
                    Row {
                        anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                        spacing: 14
                        Symbol { height: place.height; text: place.modelData.icon; color: place.here ? win.primary : win.soft }
                        LabelText { width: Math.max(0,place.width-58); height: place.height; text: place.modelData.label; visible: !win.compact; color: place.here ? win.primary : win.ink }
                    }
                    onClicked: win.browse(modelData.path,false)
                }
            }
        }
    }

    Item {
        anchors { top: parent.top; left: sidebar.right; right: parent.right; bottom: parent.bottom; margins: win.compact ? 14 : 24 }
        RowLayout {
            id: tools
            width: parent.width; height: 44; spacing: 4
            Capsule { glyph: "arrow_back"; Accessible.name: win.t("Back","Назад"); enabled: win.previous.length; onClicked: win.history(-1) }
            Capsule { glyph: "arrow_forward"; Accessible.name: win.t("Forward","Вперёд"); enabled: win.future.length; onClicked: win.history(1) }
            Capsule { glyph: "arrow_upward"; Accessible.name: win.t("Parent folder","На папку выше"); enabled: win.library.folder!=="/"; onClicked: win.browse(win.library.folder+"/..",false) }
            Item {
                Layout.fillWidth: true; Layout.preferredHeight: 44
                LabelText {
                    visible: !pathEdit.visible
                    anchors.fill: parent; leftPadding: 10
                    text: win.library.folder.split("/").pop() || "/"
                    font.pixelSize: 25; font.weight: Font.DemiBold
                    TapHandler { onTapped: {pathEdit.visible=true;pathEdit.text=win.library.folder;pathEdit.forceActiveFocus();pathEdit.selectAll()} }
                }
                TextField {
                    id: pathEdit
                    objectName: "pathEdit"
                    Accessible.name: win.t("Folder path","Путь к папке")
                    anchors.fill: parent; visible: false; color: win.ink; selectionColor: win.primary; selectedTextColor: win.contrast
                    background: Rectangle {radius: 12; color: win.panel; border.color: win.primary}
                    onAccepted: if (win.browse(text,false)) visible=false
                    onTextEdited: win.errorText=""
                    onActiveFocusChanged: if (!activeFocus) visible=false
                }
            }
            TextField {
                id: search
                objectName: "search"
                Accessible.name: win.t("Search folder","Поиск в папке")
                Layout.preferredWidth: win.compact ? 146 : Math.max(184,Math.min(260,tools.width*.3))
                Layout.preferredHeight: 42
                color: win.ink; placeholderTextColor: win.soft; selectionColor: win.primary; selectedTextColor: win.contrast
                font { family:"Rubik"; pixelSize:14 }
                placeholderText: win.compact ? win.t("Search","Поиск") : win.t("Search folder","Поиск в папке")
                leftPadding: 44; rightPadding: 14
                background: Rectangle {radius: 21; color: win.panel; border.width: search.activeFocus ? 2:0; border.color: win.ink}
                Symbol { x: 14; anchors.verticalCenter: parent.verticalCenter; text: "search" }
                onTextChanged: win.resetGrid()
                onAccepted: win.openCurrent()
                Keys.onDownPressed: grid.forceActiveFocus()
            }
            Capsule { glyph: "close"; Accessible.name: win.t("Close","Закрыть"); onClicked: win.close() }
        }
        RowLayout {
            id: filters
            anchors { top: tools.bottom; topMargin: 16; left: parent.left; right: parent.right }
            spacing: 6
            Repeater {
                model: win.ru ? ["Все","Фото","Видео","Аудио"] : ["All","Photos","Video","Audio"]
                delegate: Capsule {
                    required property int index
                    required property string modelData
                    text: modelData; solid: true; highlight: index===win.filter
                    Accessible.selected: highlight
                    onClicked: win.category(index)
                }
            }
            Item { Layout.fillWidth: true }
            Capsule {
                glyph: win.listing ? "grid_view" : "view_list"
                Accessible.name: win.listing ? win.t("Grid view","Плитка") : win.t("List view","Список")
                solid: true
                onClicked: win.listing=!win.listing
            }
        }

        Rectangle {
            id: errorBar
            anchors { top: filters.bottom; topMargin: 8; left: parent.left; right: parent.right }
            visible: !!win.errorText
            height: visible ? 44 : 0; radius: 14
            color: win.scheme.errorContainer ?? win.raised
            LabelText {
                objectName: "libraryError"
                anchors { left: parent.left; right: dismiss.left; verticalCenter: parent.verticalCenter; margins: 14 }
                text: win.errorText
                color: win.scheme.onErrorContainer ?? win.ink
                Accessible.role: Accessible.AlertMessage
                Accessible.name: text
            }
            Capsule {
                id: dismiss
                anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
                glyph: "close"; Accessible.name: win.t("Dismiss","Скрыть сообщение")
                onClicked: { win.errorText=""; grid.forceActiveFocus() }
            }
        }
        GridView {
            id: grid
            objectName: "grid"
            anchors { top: errorBar.bottom; topMargin: 12; left: parent.left; right: parent.right; bottom: footer.top; bottomMargin: 12 }
            clip: true
            focus: true
            activeFocusOnTab: true
            Accessible.name: win.t("Files and folders","Файлы и папки")
            model: win.entries
            cellWidth: win.listing ? width : width/Math.max(2,Math.floor(width/178))
            cellHeight: win.listing ? 60 : Math.round(cellWidth*.64)+52
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar {}
            Keys.onReturnPressed: win.openCurrent()
            Keys.onEnterPressed: win.openCurrent()
            Keys.onSpacePressed: win.pick(win.entries[currentIndex],true)
            delegate: Item {
                id: tile
                required property var modelData
                required property int index
                readonly property int rank: win.selected.indexOf(modelData.path)+1
                readonly property bool marked: rank>0
                readonly property bool cursor: grid.activeFocus && grid.currentIndex===tile.index
                width: grid.cellWidth; height: grid.cellHeight
                Accessible.role: Accessible.Button; Accessible.name: modelData.name
                Accessible.selectable: modelData.kind!==0
                Accessible.selected: marked
                Accessible.focused: cursor
                Accessible.description: marked ? win.t("Selection order ","Порядок выбора ") + rank : ""
                Accessible.onPressAction: win.pick(modelData,false)
                function activate(multi: bool): void {
                    grid.currentIndex = index
                    grid.forceActiveFocus()
                    win.pick(modelData,multi)
                }
                Rectangle {
                    anchors.fill: parent; anchors.margins: 4; radius: 16
                    color: tile.marked ? Qt.alpha(win.primary,.2) : hover.hovered ? win.raised : win.panel
                    border.width: tile.cursor ? 3 : tile.marked ? 1 : 0
                    border.color: tile.cursor ? win.ink : win.primary
                    Rectangle {
                        id: thumb
                        anchors { left: parent.left; top: parent.top; margins: 6 }
                        width: win.listing ? 58 : parent.width-12
                        height: win.listing ? 40 : parent.height-46
                        radius: 12; color: win.raised
                        Symbol {
                            anchors.centerIn: parent
                            text: ["folder","image","movie","music_note"][tile.modelData.kind]
                            font.pixelSize: win.listing ? 25 : 48
                            color: win.primary
                        }
                        Rectangle { id: mask; anchors.fill: parent; radius: 12; layer.enabled: true; visible: false }
                        Item {
                            anchors.fill: parent; clip: true
                            layer.enabled: art.status===Image.Ready && GraphicsInfo.api!==GraphicsInfo.Software
                            layer.effect: MultiEffect { maskEnabled:true; maskSource:mask }
                            Image { id: art; anchors.fill: parent; source: tile.modelData.preview; asynchronous: true; autoTransform:true; sourceSize: Qt.size(460,340); fillMode: Image.PreserveAspectCrop }
                        }
                        Rectangle {
                            anchors { bottom: parent.bottom; right: parent.right; margins: 6 }
                            visible: tile.modelData.kind===2 && !win.listing
                            width: 32; height: 32; radius: 16; color: "#b0000000"
                            Symbol { anchors.centerIn: parent; text:"play_arrow"; color:"white" }
                        }
                    }
                    LabelText {
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: win.listing ? 82 : 14; rightMargin: win.listing ? 64 : 32 }
                        text: tile.modelData.name; height: win.listing ? parent.height : 40
                        elide: Text.ElideMiddle; font.pixelSize: 14
                    }
                    Symbol {
                        visible: tile.modelData.kind===0
                        anchors { bottom: parent.bottom; right: parent.right; rightMargin: 9 }
                        text:"chevron_right"; height: win.listing ? parent.height : 40; font.pixelSize: 20
                    }
                    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: mouse => tile.activate(!!(mouse.modifiers & Qt.ControlModifier))
                    }
                    Rectangle {
                        visible: tile.modelData.kind!==0 && (hover.hovered || tile.marked || tile.cursor)
                        anchors { right: parent.right; top: parent.top; margins: 10 }
                        radius: 14; width: Math.max(28,rankLabel.implicitWidth+12); height: 28
                        color: tile.marked ? win.primary : "#a0000000"; border.color: tile.marked ? win.primary : "#ddffffff"
                        Symbol { visible: !tile.marked; anchors.centerIn: parent; text: "add"; color: "white"; font.pixelSize:19 }
                        LabelText {
                            id: rankLabel
                            anchors.centerIn: parent
                            text: tile.marked ? String(tile.rank) : ""
                            color: win.contrast; font.weight: Font.DemiBold
                            Accessible.ignored: true
                        }
                        MouseArea { anchors.fill: parent; onClicked: tile.activate(true) }
                    }
                }
            }
            Column {
                anchors.centerIn: parent; spacing: 12; visible: !grid.count
                Symbol { anchors.horizontalCenter: parent.horizontalCenter; text: "perm_media"; font.pixelSize: 54; color: win.primary }
                LabelText { text: win.query || win.filter ? win.t("No matches","Ничего не найдено") : win.t("No media in this folder","В этой папке нет медиафайлов"); font.pixelSize: 17 }
                LabelText { anchors.horizontalCenter: parent.horizontalCenter; text: win.t("Drop files here to open","Перетащите файлы сюда"); color: win.soft }
            }
            SwipeNavigation { onNavigate: direction => win.history(direction) }
        }
        RowLayout {
            id: footer
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: 40
            LabelText {
                Layout.fillWidth: true; font.pixelSize: 13; color: win.soft
                text: win.placeLabel || (win.selected.length ? win.t("Selected  ","Выбрано  ") + win.selected.length : win.library.folder)
                elide: Text.ElideLeft
            }
            Capsule { visible: win.selected.length; text: win.t("Clear","Сбросить"); onClicked: win.selected=[] }
            Capsule {
                objectName: "openSelection"
                text: win.t("Open","Открыть"); glyph: "arrow_forward"; highlight: true
                enabled: win.selected.length || !!win.entries[grid.currentIndex]
                onClicked: win.openCurrent()
            }
        }
    }
    DropArea {
        anchors.fill: parent
        onDropped: drop => {
            if (!drop.hasUrls) return
            if (win.dropped(drop.urls.map(u=>u.toString()))) drop.accept(Qt.CopyAction)
        }
    }
}
