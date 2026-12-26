import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.modules.nexus.common
import qs.services

PageBase {
    id: root

    title: Tr.tr("Plugins")

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.cappedWidth
        spacing: Tokens.spacing.medium

        StyledText {
            Layout.fillWidth: true
            text: Tr.tr("This version of Caelestia does not include a plugin manager.")
            color: Colours.palette.m3onSurfaceVariant
            wrapMode: Text.Wrap
        }
    }
}
