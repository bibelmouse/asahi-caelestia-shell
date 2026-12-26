pragma ComponentBehavior: Bound

import "cards"
import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.modules.bar.popouts as BarPopouts

Item {
    id: root

    signal requestNexus()

    property string expandedCapture

    function toggleCapture(card: string): void {
        expandedCapture = expandedCapture === card ? "" : card;
    }

    required property var props
    required property ScreenState screenState
    required property BarPopouts.Wrapper popouts
    required property matrix4x4 deformMatrix

    readonly property int enabledCards: (idleInhibit.active ? 1 : 0) + (record.active ? 1 : 0) + (screenshot.active ? 1 : 0) + (toggles.active ? 1 : 0)
    readonly property real idealHeight: ((idleInhibit.item as IdleInhibit)?.nonAnimHeight ?? 0) + ((record.item as Record)?.nonAnimHeight ?? 0) + screenshot.implicitHeight + ((toggles.item as Toggles)?.implicitHeight ?? 0) + layout.spacing * Math.max(0, enabledCards - 1)

    readonly property real nonAnimHeight: Math.min(idealHeight, maximumHeight)

    implicitWidth: layout.implicitWidth
    readonly property real maximumHeight: Math.max(100, screenState.modelData.height - Tokens.padding.large * 5)
    implicitHeight: Math.min(maximumHeight, layout.implicitHeight)

    Flickable {
        id: viewport

        anchors.fill: parent
        contentWidth: width
        contentHeight: layout.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height
        clip: interactive

        StyledScrollBar.vertical: StyledScrollBar {
            flickable: viewport
        }

        ColumnLayout {
            id: layout

            width: viewport.width
            spacing: Tokens.spacing.medium

            Loader {
                id: idleInhibit

                Layout.fillWidth: true
                active: Config.utilities.cards.keepAwake
                visible: active

                sourceComponent: IdleInhibit {
                    objectName: "utilitiesKeepAwake"
                }
            }

            Loader {
                id: record

                Layout.fillWidth: true
                active: Config.utilities.cards.recorder || Recorder.running
                visible: active
                z: 1

                sourceComponent: Record {
                    objectName: "utilitiesScreenRecorder"
                    expanded: root.expandedCapture === "record"
                    onExpansionRequested: root.toggleCapture("record")

                    props: root.props
                    screenState: root.screenState
                }
            }

            Loader {
                id: screenshot

                Layout.fillWidth: true
                active: CaptureSettings.values.showScreenshot
                visible: active
                z: 1

                sourceComponent: ScreenshotOptions {
                    objectName: "utilitiesScreenshot"
                    props: root.props
                    expanded: root.expandedCapture === "screenshot"
                    onExpansionRequested: root.toggleCapture("screenshot")
                    screenState: root.screenState
                }
            }

            Loader {
                id: toggles

                Layout.fillWidth: true
                active: Config.utilities.cards.quickToggles
                visible: active

                sourceComponent: Toggles {
                    objectName: "utilitiesQuickToggles"

                    onRequestNexus: root.requestNexus()
                    popouts: root.popouts
                }
            }
        }
    }

    RecordingDeleteModal {
        props: root.props
        deformMatrix: root.deformMatrix
    }
}
