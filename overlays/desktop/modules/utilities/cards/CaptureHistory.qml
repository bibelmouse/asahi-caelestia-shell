pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Models
import qs.components
import qs.components.containers
import qs.components.controls
import qs.services
import qs.utils

ColumnLayout {
    id: root

    required property var props
    required property ScreenState screenState

    property bool screenshots
    readonly property string directory: screenshots ? CaptureSettings.screenshotFolder : CaptureSettings.recordingFolder
    readonly property bool expanded: screenshots ? props.screenshotListExpanded : props.recordingListExpanded

    function openImage(path: string): void {
        screenState.utilities = false
        screenState.sidebar = false
        Quickshell.execDetached(["/usr/bin/python", Quickshell.env("XDG_CONFIG_HOME") + "/caelestia/open-capture.py", path])
    }

    function toggleExpanded(): void {
        if (screenshots)
            props.screenshotListExpanded = !expanded;
        else
            props.recordingListExpanded = !expanded;
    }

    spacing: 0

    WrapperMouseArea {
        Layout.fillWidth: true

        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggleExpanded()

        RowLayout {
            spacing: Tokens.spacing.medium

            MaterialIcon {
                Layout.alignment: Qt.AlignVCenter
                text: "list"
                fontStyle: Tokens.font.icon.large
            }

            StyledText {
                Layout.alignment: Qt.AlignVCenter
                Layout.fillWidth: true
                text: root.screenshots ? CaptureSettings.text("Screenshots", "Снимки экрана") : Tr.tr("Recordings")
                font: Tokens.font.body.medium
            }

            IconButton {
                visible: root.screenshots && CaptureSettings.values.screenshotDestination !== "file"
                icon: "content_paste"
                Accessible.name: CaptureSettings.text("Open clipboard image", "Открыть снимок из буфера")
                type: IconButton.Text
                onClicked: root.openImage("--clipboard")
            }

            IconButton {
                icon: root.expanded ? "unfold_less" : "unfold_more"
                type: IconButton.Text
                label.animate: true
                onClicked: root.toggleExpanded()
            }
        }
    }

    StyledListView {
        id: list

        model: FileSystemModel {
            path: root.directory
            nameFilters: root.screenshots ? ["screenshot_*.png"] : ["recording_*.mp4"]
            sortReverse: true
        }

        Layout.fillWidth: true
        Layout.rightMargin: -Tokens.spacing.small
        implicitHeight: (Tokens.font.body.large.pointSize + Tokens.padding.small) * (list.count === 0 ? 2 : root.expanded ? 5 : 3)
        clip: true

        StyledScrollBar.vertical: StyledScrollBar {
            flickable: list
        }

        delegate: RowLayout {
            id: recording

            required property FileSystemEntry modelData
            property string baseName

            anchors.left: list.contentItem.left
            anchors.right: list.contentItem.right
            anchors.rightMargin: Tokens.spacing.small
            spacing: Tokens.spacing.extraSmall

            Component.onCompleted: baseName = modelData.baseName

            StyledText {
                Layout.fillWidth: true
                Layout.rightMargin: Tokens.spacing.extraSmall
                text: {
                    const time = recording.baseName;
                    const matches = time.match(/^(?:recording|screenshot)_(\d{4})(\d{2})(\d{2})_(\d{2})-(\d{2})-(\d{2})/);
                    if (!matches)
                        return time;
                    const [year, month, day, hours, minutes, seconds] = matches.slice(1).map(Number);
                    const date = new Date(year, month - 1, day, hours, minutes, seconds);
                    const format = root.screenshots ? CaptureSettings.text("Screenshot at %1", "Снимок от %1")
                        : Tr.tr("Recording at %1");
                    return format.arg(Qt.formatDateTime(date, Qt.locale()));
                }
                color: imageHover.hovered ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
                elide: Text.ElideRight
                HoverHandler {
                    id: imageHover
                    enabled: root.screenshots
                    cursorShape: Qt.PointingHandCursor
                }
                TapHandler {
                    enabled: root.screenshots
                    onTapped: root.openImage(recording.modelData.path)
                }
            }

            IconButton {
                icon: root.screenshots ? "open_in_new" : "play_arrow"
                type: IconButton.Text
                onClicked: {
                    root.screenState.utilities = false;
                    root.screenState.sidebar = false;
                    if (root.screenshots)
                        root.openImage(recording.modelData.path);
                    else
                        Quickshell.execDetached([...GlobalConfig.general.apps.playback, recording.modelData.path]);
                }
            }

            IconButton {
                icon: "folder"
                type: IconButton.Text
                onClicked: {
                    root.screenState.utilities = false;
                    root.screenState.sidebar = false;
                    Quickshell.execDetached([...GlobalConfig.general.apps.explorer, root.directory]);
                }
            }

            IconButton {
                icon: "delete_forever"
                type: IconButton.Text
                label.color: Colours.palette.m3error
                stateLayer.color: Colours.palette.m3error
                onClicked: {
                    root.props.deletingScreenshot = root.screenshots;
                    root.props.recordingConfirmDelete = recording.modelData.path;
                }
            }
        }

        add: Transition {
            Anim {
                type: Anim.DefaultEffects
                property: "opacity"
                from: 0
                to: 1
            }
        }

        remove: Transition {
            Anim {
                type: Anim.DefaultEffects
                property: "opacity"
                to: 0
            }
        }

        displaced: Transition {
            Anim {
                type: Anim.DefaultEffects
                property: "opacity"
                to: 1
            }
            Anim {
                property: "y"
            }
        }

        Loader {
            asynchronous: true
            anchors.centerIn: parent

            opacity: list.count === 0 ? 1 : 0
            active: opacity > 0

            sourceComponent: ColumnLayout {
                spacing: Tokens.spacing.small

                MaterialIcon {
                    Layout.alignment: Qt.AlignHCenter
                    text: "scan_delete"
                    color: Colours.palette.m3outline
                    fontStyle: Tokens.font.icon.extraLarge

                    opacity: root.expanded ? 1 : 0
                    scale: root.expanded ? 1 : 0
                    Layout.preferredHeight: root.expanded ? implicitHeight : 0

                    Behavior on opacity {
                        Anim {
                            type: Anim.DefaultEffects
                        }
                    }

                    Behavior on scale {
                        Anim {}
                    }

                    Behavior on Layout.preferredHeight {
                        Anim {}
                    }
                }

                RowLayout {
                    spacing: Tokens.spacing.medium

                    MaterialIcon {
                        Layout.alignment: Qt.AlignHCenter
                        text: "scan_delete"
                        color: Colours.palette.m3outline

                        opacity: !root.expanded ? 1 : 0
                        scale: !root.expanded ? 1 : 0
                        Layout.preferredWidth: !root.expanded ? implicitWidth : 0

                        Behavior on opacity {
                            Anim {
                                type: Anim.DefaultEffects
                            }
                        }

                        Behavior on scale {
                            Anim {}
                        }

                        Behavior on Layout.preferredWidth {
                            Anim {}
                        }
                    }

                    StyledText {
                        text: !root.screenshots ? Tr.tr("No recordings found")
                            : CaptureSettings.values.screenshotDestination === "clipboard"
                            ? CaptureSettings.text("Clipboard only", "Только в буфере обмена")
                            : CaptureSettings.text("No screenshots found", "Снимков пока нет")
                        color: Colours.palette.m3outline
                    }
                }
            }

            Behavior on opacity {
                Anim {
                    type: Anim.DefaultEffects
                }
            }
        }

        Behavior on implicitHeight {
            Anim {}
        }
    }
}
