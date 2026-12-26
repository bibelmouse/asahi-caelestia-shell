import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components.controls

ConnectedRect {
    id: root

    property alias text: field.text
    property alias placeholderText: field.placeholderText

    Layout.fillWidth: true
    implicitHeight: field.implicitHeight + 2 * Tokens.padding.medium

    function clear(): void { field.clear(); }

    StyledTextField {
        id: field

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.margins: Tokens.padding.largeIncreased
        leadingIcon: "search"
        floatingLabel: false
        Accessible.name: placeholderText
    }
}
