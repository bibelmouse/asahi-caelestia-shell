pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls

Drawer {
    id: root
    required property var host
    objectName: "queue"
    edge: Qt.RightEdge
    width: Math.min(390, host.width * .78)
    height: host.height
    modal: true
    interactive: opened
    focus: true
    background: Rectangle { color: root.host.panel }
    Overlay.modal: Rectangle { color: "#66000000" }
    onOpened: {
        queue.currentIndex = host.index
        queue.positionViewAtIndex(host.index,ListView.Center)
        queue.forceActiveFocus()
    }
    function choose(index: int): void {
        if (index < 0 || index >= queue.count) return
        close()
        host.go(index)
    }
    Row {
        id: heading
        anchors { left: parent.left; right: parent.right; margins: 16; top: parent.top }
        height: 46
        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 44
            text: (root.host.ru ? "Очередь" : "Queue") + "   ·   " + root.host.photos.length
            color: root.host.ink
            font { family: "Rubik"; pixelSize: 22; weight: Font.Medium }
        }
        ToolButton {
            id: closeButton
            anchors.verticalCenter: parent.verticalCenter
            width: 38; height: 38
            text: "close"; font.family: "Material Symbols Rounded"; font.pixelSize: 23
            palette.buttonText: root.host.ink
            Accessible.name: root.host.ru ? "Закрыть очередь" : "Close queue"
            background: Rectangle {
                radius: 19; color: closeButton.hovered ? root.host.hoverPanel : "transparent"
                border.width: closeButton.visualFocus ? 2 : 0; border.color: root.host.ink
            }
            onClicked: root.close()
        }
    }
    ListView {
        id: queue
        objectName: "queueList"
        anchors { top: heading.bottom; bottom: parent.bottom; left: parent.left; right: parent.right; margins: 12 }
        clip: true
        spacing: 4
        model: root.host.photos
        activeFocusOnTab: true
        Accessible.name: root.host.ru ? "Очередь" : "Queue"
        keyNavigationEnabled: true
        Keys.onReturnPressed: root.choose(currentIndex)
        Keys.onEnterPressed: root.choose(currentIndex)
        Keys.onSpacePressed: root.choose(currentIndex)
        reuseItems: true
        ScrollBar.vertical: ScrollBar {}
        delegate: AbstractButton {
            id: row
            required property int index
            required property var modelData
            width: queue.width - 10
            height: 56
            readonly property bool chosen: row.index === root.host.index
            readonly property bool cursor: queue.activeFocus && queue.currentIndex===row.index
            Accessible.name: modelData.name
            Accessible.selected: chosen
            Accessible.focused: cursor
            focusPolicy: Qt.NoFocus
            background: Rectangle {
                radius: 15
                color: row.chosen ? Qt.alpha(root.host.accent,0.2) : row.hovered ? root.host.hoverPanel : "transparent"
                border.width: row.cursor ? 2 : 0
                border.color: root.host.ink
            }
            contentItem: Row {
                spacing: 10
                leftPadding: 8
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    Accessible.ignored: true
                    width: 30; horizontalAlignment: Text.AlignHCenter
                    color: row.chosen ? root.host.accent : root.host.muted
                    text: row.chosen ? "graphic_eq" : String(row.index + 1)
                    font { family: row.chosen ? "Material Symbols Rounded" : "Rubik"; pixelSize: row.chosen ? 24 : 14 }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    Accessible.ignored: true
                    text: row.modelData.video ? "movie" : row.modelData.audio ? "music_note" : "image"
                    font { family: "Material Symbols Rounded"; pixelSize: 21 }
                    color: row.chosen ? root.host.accent : root.host.muted
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: row.width - 113; elide: Text.ElideMiddle
                    text: row.modelData.name; textFormat: Text.PlainText
                    font { family: "Rubik"; pixelSize: 15; weight: row.chosen ? Font.DemiBold : Font.Normal }
                    color: root.host.ink
                }
            }
            onClicked: root.choose(row.index)
        }
    }
}
