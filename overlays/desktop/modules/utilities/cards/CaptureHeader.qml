pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services

RowLayout {
    id: root

    required property string icon
    required property string title
    required property string action
    required property string actionIcon
    property bool recording
    property bool busy
    required property bool expanded
    signal expansionRequested
    signal activated

    spacing: Tokens.spacing.medium

    StyledRect {
        implicitWidth: implicitHeight
        implicitHeight: symbol.implicitHeight + Tokens.padding.small * 2
        radius: Tokens.rounding.full
        color: root.recording ? Colours.palette.m3errorContainer : Colours.palette.m3secondaryContainer

        MaterialIcon {
            id: symbol
            anchors.centerIn: parent
            text: root.icon
            fontStyle: Tokens.font.icon.large
            color: root.recording ? Colours.palette.m3onErrorContainer : Colours.palette.m3onSecondaryContainer
        }
    }

    StyledText {
        Layout.fillWidth: true
        text: root.title
        font: Tokens.font.body.medium
        elide: Text.ElideRight
    }

    IconButton {
        objectName: "captureDetails"
        readonly property string description: root.expanded
            ? CaptureSettings.text("Hide options and history", "Скрыть параметры и историю")
            : CaptureSettings.text("Show options and history", "Показать параметры и историю")

        icon: root.expanded ? "expand_less" : "expand_more"
        type: IconButton.Text
        Accessible.name: description
        onClicked: root.expansionRequested()
    }

    IconButton {
        objectName: "captureAction"
        icon: root.actionIcon
        disabled: root.busy
        isRound: true
        Accessible.name: root.action
        onClicked: root.activated()
    }
}
