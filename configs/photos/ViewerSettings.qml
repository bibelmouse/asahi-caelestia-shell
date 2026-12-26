pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Popup {
    id: root
    objectName: "options"
    required property var host
    required property var player
    required property var prefs
    property int tab: 0
    function t(en: string, ru: string): string {return host.ru ? ru : en}
    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(host.width-32, 620)
    height: Math.min(host.height-32, Math.max(328, rows.implicitHeight+167))
    Behavior on height { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    padding: 22
    modal: true; focus: true
    palette.window: host.panel
    palette.windowText: host.ink
    palette.text: host.ink
    palette.buttonText: host.ink
    palette.button: host.hoverPanel
    palette.base: host.raisedPanel
    palette.highlight: host.accent
    palette.highlightedText: host.contrast
    palette.light: host.outline
    font.family: "Rubik"
    font.pixelSize: 14
    Overlay.modal: Rectangle { color: "#80000000" }
    background: Rectangle { radius: 22; color: root.host.panel; border.color: root.host.outline }
    component Option: Switch {
        id: option
        Layout.fillWidth: true
        Layout.preferredHeight: 38
        padding: 6
        focusPolicy: Qt.StrongFocus
        background: Rectangle {
            radius: 11
            color: option.hovered ? root.host.raisedPanel : "transparent"
            border.width: option.visualFocus ? 2 : 0
            border.color: root.host.ink
        }
        indicator: Rectangle {
            width: 39; height: 22; radius: 11; x: parent.width-width-8; anchors.verticalCenter: parent.verticalCenter
            color: parent.checked ? root.host.accent : root.host.outline
            Rectangle {
                x: parent.parent.checked ? 19 : 3
                y: 3; width: 16; height: 16; radius: 8
                color: parent.parent.checked ? root.host.contrast : root.host.muted
                Behavior on x { NumberAnimation { duration: 130 } }
            }
        }
        contentItem: Text {
            text: parent.text; font: parent.font; color: root.host.ink
            verticalAlignment: Text.AlignVCenter; rightPadding: 52; elide: Text.ElideRight
        }
    }
    component NumberLine: RowLayout {
        id: line
        required property string label
        required property real value
        required property real from
        required property real to
        required property real step
        required property string unit
        signal edited(real number)
        Layout.fillWidth: true
        Label { text: line.label; Layout.fillWidth: true; leftPadding: 6; color: root.host.ink }
        Slider {
            id: slider
            Accessible.name: line.label
            Accessible.description: line.value+line.unit
            focusPolicy: Qt.StrongFocus
            Layout.preferredWidth: Math.min(196,root.width*0.32)
            Layout.preferredHeight: 34
            horizontalPadding: 7
            from: line.from; to: line.to; value: line.value; stepSize: line.step
            snapMode: Slider.SnapAlways
            background: Rectangle {
                x: slider.leftPadding; y: (slider.height-height)/2
                width: slider.availableWidth; height: 6; radius: 3
                color: root.host.outline
                Rectangle {
                    width: slider.visualPosition*parent.width; height: parent.height
                    radius: 3; color: root.host.accent
                }
            }
            handle: Rectangle {
                width: 16; height: 16; radius: 8
                x: slider.leftPadding + slider.visualPosition * (slider.availableWidth-width)
                y: (slider.height-height)/2
                color: root.host.accent
                Rectangle {
                    anchors.fill: parent; anchors.margins: -4
                    radius: 12; color: "transparent"; border.width: 2; border.color: root.host.ink
                    visible: slider.visualFocus || slider.pressed
                }
            }
            onMoved: line.edited(Math.round(value*100)/100)
        }
        Label { text: line.value+line.unit; horizontalAlignment: Text.AlignRight; Layout.preferredWidth: 62; rightPadding: 6; color: root.host.ink }
    }
    component TrackList: ColumnLayout {
        required property string kind
        readonly property var choices: root.player.tracks.filter(t => t.type === kind)
        Layout.fillWidth: true
        Label {
            visible: !parent.choices.length
            text: root.t("No tracks in this file", "В файле нет дорожек этого типа")
            color: root.host.muted
        }
        Repeater {
            model: parent.choices
            delegate: RadioButton {
                id: track
                required property var modelData
                Layout.fillWidth: true
                Layout.preferredHeight: 36
                focusPolicy: Qt.StrongFocus
                checked: modelData.active
                text: modelData.id + "    " + (modelData.label || "—") + "    ·    " + modelData.codec
                background: Rectangle {
                    radius: 11
                    color: track.checked ? Qt.alpha(root.host.accent,.15) : track.hovered ? root.host.raisedPanel : "transparent"
                    border.width: track.visualFocus ? 2 : 0
                    border.color: root.host.ink
                }
                indicator: Rectangle {
                    x: 10; anchors.verticalCenter: parent.verticalCenter
                    width: 18; height: 18; radius: 9
                    color: "transparent"; border.width: 2
                    border.color: track.checked ? root.host.accent : root.host.muted
                    Rectangle {
                        anchors.centerIn: parent; width: 10; height: 10; radius: 5
                        color: root.host.accent; visible: track.checked
                    }
                }
                contentItem: Text {
                    text: track.text; textFormat: Text.PlainText
                    leftPadding: 34; rightPadding: 8
                    color: root.host.ink; font: track.font
                    verticalAlignment: Text.AlignVCenter; elide: Text.ElideMiddle
                }
                onClicked: {
                    if (modelData.type==="sub") root.prefs.subtitles=true
                    root.player.track(modelData.type,modelData.id)
                }
            }
        }
    }
    ColumnLayout {
        anchors.fill: parent; spacing: 12
        RowLayout {
            Layout.fillWidth: true
            Label {
                text: root.t("Settings","Настройки"); color: root.host.ink; Layout.fillWidth: true
                font { pixelSize: 24; weight: Font.DemiBold }
            }
            ToolButton {
                id: closeButton
                text: "close"; font.family: "Material Symbols Rounded"; font.pixelSize: 22
                Accessible.name: root.t("Close settings","Закрыть настройки")
                Layout.preferredWidth: 36; Layout.preferredHeight: 36
                background: Rectangle {
                    radius: 18; color: closeButton.hovered ? root.host.hoverPanel : "transparent"
                    border.color: root.host.ink; border.width: closeButton.visualFocus ? 2 : 0
                }
                onClicked: root.close()
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Repeater {
                model: root.host.ru ? ["Плеер","Звук","Субтитры","Вид"] : ["Playback","Audio","Subtitles","View"]
                delegate: AbstractButton {
                    id: btn
                    required property int index
                    required property string modelData
                    text: modelData
                    readonly property bool active: btn.index===root.tab
                    Accessible.role: Accessible.PageTab
                    Accessible.name: text
                    Accessible.selected: active
                    focusPolicy: Qt.StrongFocus
                    Layout.fillWidth: true; Layout.preferredWidth: 120; Layout.preferredHeight: 36
                    background: Rectangle {
                        radius: 18
                        color: btn.active ? root.host.accent : btn.hovered ? root.host.hoverPanel : root.host.raisedPanel
                        border.color: btn.active ? root.host.contrast : root.host.ink
                        border.width: btn.visualFocus ? 2 : 0
                    }
                    contentItem: Text {
                        text: btn.text; color: btn.active ? root.host.contrast:root.host.ink
                        font: btn.font; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                    }
                    onClicked: root.tab=btn.index
                }
            }
        }
        Flickable {
            id: scroll
            Layout.fillHeight: true; Layout.fillWidth: true
            contentHeight: rows.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            ScrollBar.vertical: ScrollBar {}
            Connections { target: root; function onTabChanged(): void {scroll.contentY=0} }
            Connections {
                target: root.host
                enabled: root.opened
                function onActiveFocusItemChanged(): void {
                    const item = root.host.activeFocusItem
                    if (!item || !item.visualFocus) return
                    let ancestor = item.parent
                    while (ancestor && ancestor!==rows) ancestor=ancestor.parent
                    if (!ancestor) return
                    const top = item.mapToItem(rows,0,0).y
                    if (top < scroll.contentY) scroll.contentY=top
                    else if (top + item.height > scroll.contentY + scroll.height)
                        scroll.contentY = top + item.height - scroll.height
                }
            }
            ColumnLayout {
                id: rows
                width: scroll.width-12; spacing: 6
                ColumnLayout {
                    visible: root.tab===0; Layout.fillWidth: true
                    NumberLine { label: root.t("Playback speed","Скорость"); value: root.prefs.rate; from: .25; to: 3; step: .25; unit: "×"; onEdited: n=>root.prefs.rate=n }
                    NumberLine { label: root.t("Seek step","Шаг перемотки"); value: root.prefs.jump; from: 5; to: 60; step: 5; unit: root.t(" s"," с"); onEdited: n=>root.prefs.jump=n }
                    Option { text: root.t("Start playback on open","Воспроизводить при открытии"); checked: root.prefs.autoPlay; onClicked: root.prefs.autoPlay=checked }
                    Option { text: root.t("Remember playback position","Запоминать позицию"); checked: root.prefs.resume; onClicked: root.prefs.resume=checked }
                    Option { text: root.t("Repeat current file","Повторять текущий файл"); checked: root.prefs.loop; onClicked: {root.prefs.loop=checked;if (checked) root.prefs.nextVideo=false} }
                    Option { text: root.t("Play next media file","Воспроизводить следующий файл"); checked: root.prefs.nextVideo; onClicked: {root.prefs.nextVideo=checked;if (checked) root.prefs.loop=false} }
                    Option { text: root.t("Media keys and Touch Bar (MPRIS)","Медиаклавиши и Touch Bar (MPRIS)"); checked: root.prefs.integrated; onClicked: root.prefs.integrated=checked }
                }
                ColumnLayout {
                    visible: root.tab===1; Layout.fillWidth: true
                    NumberLine { label: root.t("Volume","Громкость"); value: root.prefs.volume; from: 0; to: 100; step: 1; unit: "%"; onEdited: n=>{root.prefs.muted=false;root.prefs.volume=n} }
                    NumberLine { label: root.t("Audio delay","Задержка звука"); value: root.prefs.audioDelay; from: -2; to: 2; step: .05; unit: root.t(" s"," с"); onEdited: n=>root.prefs.audioDelay=n }
                    Option { text: root.t("Preserve pitch","Сохранять высоту голоса"); checked: root.prefs.pitch; onClicked: root.prefs.pitch=checked }
                    TrackList { kind: "audio" }
                }
                ColumnLayout {
                    visible: root.tab===2; Layout.fillWidth: true
                    Option { text: root.t("Show subtitles","Показывать субтитры"); checked: root.prefs.subtitles; onClicked: root.prefs.subtitles=checked }
                    NumberLine { label: root.t("Text size","Размер текста"); value: root.prefs.subtitleSize; from: 20; to: 80; step: 2; unit: ""; onEdited: n=>root.prefs.subtitleSize=n }
                    NumberLine { label: root.t("Subtitle delay","Задержка субтитров"); value: root.prefs.subDelay; from: -5; to: 5; step: .1; unit: root.t(" s"," с"); onEdited: n=>root.prefs.subDelay=n }
                    TrackList { kind: "sub" }
                    Button {
                        id: subtitleFile
                        objectName: "subtitleFile"
                        text: root.t("Open subtitle file…","Открыть файл субтитров…")
                        enabled: root.host.media
                        focusPolicy: Qt.StrongFocus
                        horizontalPadding: 16; Layout.preferredHeight: 38
                        opacity: enabled ? 1 : .45
                        background: Rectangle {
                            radius: 19; color: subtitleFile.hovered ? root.host.hoverPanel : root.host.raisedPanel
                            border.width: subtitleFile.visualFocus ? 2 : 0; border.color: root.host.ink
                        }
                        onClicked: if (root.player.subtitle()) root.prefs.subtitles=true
                    }
                }
                ColumnLayout {
                    visible: root.tab===3; Layout.fillWidth: true
                    Option { text: root.t("Photo thumbnail strip","Лента миниатюр для фото"); checked: root.prefs.showFilm; onClicked: root.prefs.showFilm=checked }
                    Option { text: root.t("Slide between files","Перелистывание"); checked: root.prefs.animate; onClicked: root.prefs.animate=checked }
                    Option { text: root.t("Crop video to fill","Заполнить окно с обрезкой"); checked: root.prefs.crop; onClicked: root.prefs.crop=checked }
                    Option {
                        objectName: "hardwareDecoder"
                        text: root.player.appleAvd ? root.t("Use Apple AVD","Декодирование Apple AVD")
                                                   : root.t("Hardware decoding","Аппаратное декодирование")
                        checked: root.player.appleAvd ? root.prefs.appleAvd : root.prefs.hardware
                        onClicked: {
                            if (root.player.appleAvd) root.prefs.appleAvd = checked
                            else root.prefs.hardware = checked
                        }
                    }
                    Label { color: root.host.muted; text: root.player.rendererName || "Caelestia Media"; Layout.fillWidth: true; wrapMode: Text.Wrap }
                    Label {
                        color: root.host.muted
                        visible: root.host.photo.video && root.player.loaded
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        text: {
                            const method = root.player.decoder
                            const name = !method || method === "no" ? root.t("Software (CPU)","Программный (CPU)")
                                : root.player.appleAvd && method === "vaapi" ? "Apple AVD · VA-API"
                                : root.player.appleAvd && method === "vaapi-copy" ? "Apple AVD · VA-API Copy" : method
                            return root.t("Decoder","Декодер")+" · "+name
                        }
                    }
                }
            }
        }
    }
}
