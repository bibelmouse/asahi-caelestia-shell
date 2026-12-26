pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.containers
import qs.components.controls
import qs.services
import qs.modules.nexus

ColumnLayout {
    id: root

    required property string title
    required property NexusState nState
    property bool isSubPage
    property Component pinnedControls
    property Component scrollContent
    readonly property int cappedWidth: Math.min(Tokens.sizes.nexus.maxContentWidth, width)
    readonly property alias flickable: flickable

    default property Item contentChild

    spacing: Tokens.spacing.extraLargeIncreased

    MouseArea { // Prevent clicks from reaching flickable
        z: 1
        implicitWidth: header.implicitWidth
        implicitHeight: header.implicitHeight - Layout.bottomMargin
        Layout.bottomMargin: -flickable.topMargin // Extra height to block clicks on flickable top margin
        onClicked: focus = true

        RowLayout {
            id: header

            spacing: Tokens.spacing.largeIncreased

            Loader {
                visible: active
                active: root.isSubPage
                asynchronous: true
                sourceComponent: IconButton {
                    icon: "arrow_back"
                    font: Tokens.font.icon.medium
                    type: IconButton.Tonal
                    isRound: true
                    inactiveColour: Colours.tPalette.m3surfaceContainerHigh
                    inactiveOnColour: Colours.palette.m3onSurfaceVariant
                    onClicked: root.nState.closeSubPage()
                }
            }

            StyledText {
                Layout.fillWidth: true
                text: root.title
                font: Tokens.font.title.large
                elide: Text.ElideRight
            }
        }
    }

    Loader {
        z: 2
        Layout.fillWidth: true
        Layout.leftMargin: (root.width - root.cappedWidth) / 2
        Layout.rightMargin: Layout.leftMargin
        Layout.bottomMargin: -Tokens.spacing.extraLargeIncreased + Tokens.spacing.small
        visible: active
        active: root.pinnedControls !== null
        sourceComponent: root.pinnedControls
    }

    Loader {
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: active
        active: root.scrollContent !== null
        sourceComponent: root.scrollContent
    }

    VerticalFadeFlickable {
        id: flickable

        visible: root.scrollContent === null

        boundsMovement: Flickable.StopAtBounds

        Layout.fillWidth: true
        Layout.fillHeight: true

        Layout.topMargin: root.pinnedControls ? 0 : -topMargin
        topMargin: Tokens.padding.large
        bottomMargin: Tokens.padding.extraLarge

        contentHeight: root.contentChild?.implicitHeight ?? 0
        contentItem.children: [root.contentChild]

        TapHandler {
            onTapped: flickable.focus = true
        }
    }
}
