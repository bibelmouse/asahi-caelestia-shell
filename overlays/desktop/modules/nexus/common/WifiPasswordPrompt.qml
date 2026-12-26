pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services

NexusPopup {
    id: root

    property string networkName
    signal submitted(string password)

    onOpened: passwordInput.forceActiveFocus()
    onClosed: passwordInput.clear()

    contentItem: ColumnLayout {
        spacing: Tokens.spacing.medium

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            MaterialIcon {
                text: "wifi_lock"
                color: Colours.palette.m3primary
                fontStyle: Tokens.font.icon.medium
            }

            StyledText {
                Layout.fillWidth: true
                text: root.networkName || "Wi-Fi"
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font: Tokens.font.title.medium
            }
        }

        StyledTextField {
            id: passwordInput

            Layout.fillWidth: true
            Layout.minimumWidth: 0
            floatingLabel: false
            placeholderText: DesktopInput.text("Пароль Wi-Fi", "Wi-Fi password")
            Accessible.name: placeholderText
            echoMode: TextInput.Password
            inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase

            onAccepted: {
                if (!text.length)
                    return;
                root.submitted(text);
                root.close();
            }
            Keys.onEscapePressed: root.close()
        }

    }
}
