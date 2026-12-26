pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as Controls
import Caelestia.Config
import qs.components
import qs.services

Controls.Popup {
    id: root

    property int preferredWidth: 384

    parent: Controls.Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(preferredWidth, Math.max(1, (parent?.width ?? preferredWidth + 32) - 32))
    padding: contentItem?.Tokens.padding.large ?? 16
    margins: 16
    modal: true
    focus: true
    closePolicy: Controls.Popup.CloseOnEscape

    background: StyledRect {
        radius: Tokens.rounding.large
        color: Colours.palette.m3surfaceContainerHigh
        border.color: Colours.palette.m3outlineVariant
        border.width: 1
    }

    Controls.Overlay.modal: Rectangle {
        color: Qt.alpha(Colours.palette.m3scrim, 0.44)
    }
}
