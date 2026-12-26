import QtQuick
import QtQuick.Layouts
import Caelestia.Config

Item {
    id: root
    required property var lock
    Center {
        anchors.centerIn: parent
        height: parent.height
        width: centerWidth
        lock: root.lock
    }
}
