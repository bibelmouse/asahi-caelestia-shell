pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import QtQuick.Controls
import QtQuick.Effects
import QtCore
import Caelestia.Media

Window {
    id: win
    required property var photos
    required property int initial
    required property var scheme
    readonly property color accent: scheme.primary ?? "#c1bbfa"
    readonly property color paper: scheme.surface ?? "#101015"
    readonly property color panel: scheme.surfaceContainer ?? "#19191e"
    readonly property color raisedPanel: scheme.surfaceContainerHigh ?? "#25252b"
    readonly property color hoverPanel: scheme.surfaceContainerHighest ?? "#33333c"
    readonly property color outline: scheme.outlineVariant ?? "#414148"
    readonly property color contrast: scheme.onPrimary ?? "#18181b"
    readonly property bool media: photo.video || photo.audio
    readonly property bool hiddenBars: full && !controlsVisible && !options.opened && !queue.opened
    readonly property bool viewerKeys: !options.visible && !queue.visible
    readonly property bool overlayVideo: full && media
    property bool controlsVisible: true
    readonly property bool tiny: width < 780
    function wake(): void { controlsVisible = true; hideTimer.restart() }
    onFullChanged: wake()
    Timer { id: hideTimer; interval: 2600; onTriggered: if (win.full && !options.opened && !controller.hovered && !toolbarHover.hovered && !timeline.pressed && !queue.visible) win.controlsVisible = false }
    HoverHandler { onPointChanged: win.wake() }
    Settings {
        id: prefs
        category: "viewer"
        property bool autoPlay: true
        property bool resume: true
        property bool loop: false
        property bool nextVideo: false
        property bool integrated: true
        property bool animate: true
        property bool showFilm: true
        property bool subtitles: true
        property bool muted: false
        property bool hardware: false
        property bool appleAvd: true
        property int volume: 80
        property real rate: 1
        property int jump: 10
        property int subtitleSize: 44
        property real subDelay: 0
        property real audioDelay: 0
        property bool crop: false
        property bool pitch: true
        onVolumeChanged: player.configure("volume",String(volume))
        onMutedChanged: player.configure("mute",muted ? "yes":"no")
        onRateChanged: player.configure("speed",String(rate))
        onSubtitleSizeChanged: player.configure("sub-font-size",String(subtitleSize))
        onSubDelayChanged: player.configure("sub-delay",String(subDelay))
        onAudioDelayChanged: player.configure("audio-delay",String(audioDelay))
        onCropChanged: player.configure("panscan",crop?"1":"0")
        onHardwareChanged: if (!player.appleAvd) win.syncDecoder()
        onAppleAvdChanged: if (player.appleAvd) win.syncDecoder()
        onSubtitlesChanged: player.configure("sub-visibility",subtitles?"yes":"no")
        onPitchChanged: player.configure("audio-pitch-correction",pitch?"yes":"no")
        onResumeChanged: player.remember(resume)
    }
    function syncDecoder(): void {
        const enabled = player.appleAvd ? prefs.appleAvd : prefs.hardware
        player.configure("hwdec",enabled ? "auto-safe" : "no")
    }
    function sync(): void {
        player.configure("volume",String(prefs.volume))
        player.configure("mute",prefs.muted?"yes":"no")
        player.configure("speed",String(prefs.rate))
        syncDecoder()
        player.configure("panscan",prefs.crop?"1":"0")
        player.configure("sub-visibility",prefs.subtitles?"yes":"no")
        player.configure("sub-font-size",String(prefs.subtitleSize))
        player.configure("audio-delay",String(prefs.audioDelay))
        player.configure("sub-delay",String(prefs.subDelay))
        player.configure("audio-pitch-correction",prefs.pitch?"yes":"no")
    }
    Component.onCompleted: sync()
    onClosing: {player.remember(prefs.resume); prefs.sync()}
    function skip(direction: int): void { player.seek(player.position + direction * prefs.jump); wake() }
    function toggle(): void { player.play(player.paused || player.ended); wake() }
    function time(seconds: real): string {
        const s = Math.floor(Math.max(0,seconds))
        const lead = (n) => (n<10 ? "0":"")+n
        return (s>=3600 ? Math.floor(s/3600)+":" : "") + lead(Math.floor(s/60)%60) + ":" + lead(s%60)
    }
    function go(i: int): void { flip.jump(i) }
    function optionsPage(tab: int): void { options.tab = tab; options.open(); wake() }
    required property bool ru
    property int index: initial
    readonly property var photo: photos[index]
    readonly property bool full: visibility === Window.FullScreen
    readonly property bool many: photos.length > 1
    readonly property bool film: prefs.showFilm
    property real zoom: 1
    property int rotationSteps: 0
    property int direction: 1
    property bool maximizedBefore: false
    readonly property color ink: scheme.onSurface ?? "#f5f3f8"
    readonly property color muted: scheme.onSurfaceVariant ?? "#bbb9c4"
    width: Math.min(1080, Screen.width * 0.88)
    height: Math.min(740, Screen.height * 0.86)
    minimumWidth: 520
    minimumHeight: 340
    color: media ? "black" : paper
    title: photo.name + (media ? " — Caelestia Media" : " — Caelestia Photos")
    visible: true

    function fit(): void {
        zoom = 1;
        still.pan.x = still.pan.y = 0;
    }
    function magnify(ratio: real): void {
        zoom = Math.min(8, Math.max(1, zoom * ratio));
        if (zoom === 1)
            fit();
        else
            clampPan();
    }
    function clampPan(): void {
        still.pan.x = Math.min(still.pan.limitX, Math.max(-still.pan.limitX, still.pan.x));
        still.pan.y = Math.min(still.pan.limitY, Math.max(-still.pan.limitY, still.pan.y));
    }
    function select(i: int): void {
        if (i < 0 || i >= photos.length || i === index)
            return;
        direction = i > index ? 1 : -1;
        fit();
        rotationSteps = 0;
        index = i;
    }
    function fullscreen(): void {
        if (full) {
            if (maximizedBefore) showMaximized();
            else showNormal();
        } else {
            maximizedBefore = visibility === Window.Maximized;
            showFullScreen();
        }
    }

    Shortcut { sequence: "Space"; enabled: win.media && win.viewerKeys; onActivated: win.toggle() }
    Shortcut { sequence: "Ctrl+O"; enabled: win.viewerKeys; onActivated: player.open() }
    Shortcut { sequence: "Ctrl+,"; enabled: win.viewerKeys; onActivated: win.optionsPage(0) }
    Shortcut { sequence: "F2"; enabled: win.viewerKeys; onActivated: win.media ? queue.open() : prefs.showFilm = !prefs.showFilm }
    Shortcut { sequence: "F3"; enabled: win.viewerKeys; onActivated: win.optionsPage(2) }
    Shortcut { sequence: "F4"; enabled: win.viewerKeys; onActivated: if (!win.media) { win.fit(); win.rotationSteps++ } }
    Shortcut { sequence: "F5"; enabled: win.viewerKeys; onActivated: win.optionsPage(1) }
    Shortcut { sequence: "F6"; enabled: win.viewerKeys; onActivated: prefs.subtitles = !prefs.subtitles }
    Shortcut { sequence: "F7"; enabled: win.viewerKeys; onActivated: prefs.rate = prefs.rate >= 2 ? 0.5 : prefs.rate + .25 }
    Shortcut { sequence: "F8"; enabled: win.viewerKeys; onActivated: prefs.muted = !prefs.muted }
    Shortcut { sequence: "F9"; enabled: !win.media && win.viewerKeys; onActivated: win.magnify(0.8) }
    Shortcut { sequence: "F10"; enabled: !win.media && win.viewerKeys; onActivated: win.magnify(1.25) }
    Shortcut { sequence: "Ctrl+Left"; enabled: win.viewerKeys; onActivated: flip.step(-1) }
    Shortcut { sequence: "Ctrl+Right"; enabled: win.viewerKeys; onActivated: flip.step(1) }
    Shortcut { sequence: "Left"; enabled: win.viewerKeys; onActivated: win.media ? win.skip(-1) : flip.step(-1) }
    Shortcut { sequence: "Right"; enabled: win.viewerKeys; onActivated: win.media ? win.skip(1) : flip.step(1) }
    Shortcut { sequence: "Home"; enabled: win.viewerKeys; onActivated: win.go(0) }
    Shortcut { sequence: "End"; enabled: win.viewerKeys; onActivated: win.go(win.photos.length - 1) }
    Shortcut { sequence: "Escape"; enabled: win.viewerKeys; onActivated: win.full ? win.fullscreen() : win.close() }
    Shortcut { sequence: "F11"; enabled: win.viewerKeys; onActivated: win.fullscreen() }
    Shortcut { sequences: ["+", "="]; enabled: !win.media && win.viewerKeys; onActivated: win.magnify(1.25) }
    Shortcut { sequence: "-"; enabled: !win.media && win.viewerKeys; onActivated: win.magnify(0.8) }
    Shortcut { sequence: "0"; enabled: !win.media && win.viewerKeys; onActivated: win.fit() }

    component ActionIcon: AbstractButton {
        id: control
        required property string glyph
        required property string label
        property bool raised: false
        property bool selected: false
        Accessible.name: label
        width: 36
        height: 36
        opacity: enabled ? 1 : 0.26
        focusPolicy: Qt.TabFocus
        background: Rectangle {
            radius: height / 2
            color: control.down ? win.hoverPanel : control.selected ? win.accent : control.hovered ? win.hoverPanel : control.raised ? Qt.alpha(win.panel,0.86) : "transparent"
            border.width: control.visualFocus ? 2 : 0
            border.color: control.selected ? win.contrast : win.accent
            Behavior on color { ColorAnimation { duration: 120 } }
        }
        contentItem: Text {
            text: control.glyph
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            font.family: "Material Symbols Rounded"
            font.pixelSize: control.raised ? 29 : 22
            color: control.selected && !control.down ? win.contrast : win.ink
        }
        HoverHandler { cursorShape: Qt.PointingHandCursor }
    }

    Rectangle {
        id: header
        z: 2
        HoverHandler { id: toolbarHover }
        MouseArea { anchors.fill: parent }
        color: win.panel
        visible: !win.hiddenBars
        anchors { top: parent.top; left: parent.left; right: parent.right }
        height: visible ? 56 : 0
        Rectangle {
            id: counter
            anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter }
            width: count.implicitWidth + 26
            height: 30
            radius: 15
            color: Qt.alpha(win.accent, 0.13)
            Text {
                id: count
                anchors.centerIn: parent
                text: (win.index + 1) + "  /  " + win.photos.length
                font { family: "Rubik"; pixelSize: 14; weight: Font.DemiBold }
                color: win.accent
            }
        }
        Text {
            anchors { left: counter.right; right: actions.left; margins: 16; verticalCenter: parent.verticalCenter }
            text: win.photo.name
            textFormat: Text.PlainText
            elide: Text.ElideMiddle
            font { family: "Rubik"; pixelSize: 16; weight: Font.Medium }
            color: win.ink
        }
        Row {
            id: actions
            spacing: 3
            anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
            ActionIcon {
                glyph: "folder_open"; label: win.ru ? "Открыть" : "Open"
                onClicked: player.open()
            }
            ActionIcon {
                visible: !win.media && !win.tiny
                glyph: "remove"; label: win.ru ? "Уменьшить" : "Zoom out"
                enabled: win.zoom > 1
                onClicked: win.magnify(0.8)
            }
            AbstractButton {
                visible: !win.media && !win.tiny
                width: 56; height: 36
                Accessible.name: win.ru ? "Вписать" : "Fit"
                contentItem: Text {
                    text: win.zoom === 1 ? (win.ru ? "Авто" : "Fit") : Math.round(win.zoom * 100) + "%"
                    color: win.muted
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    font.pixelSize: 13
                }
                onClicked: win.fit()
            }
            ActionIcon {
                visible: !win.media && !win.tiny
                glyph: "add"; label: win.ru ? "Увеличить" : "Zoom in"
                enabled: win.zoom < 8
                onClicked: win.magnify(1.25)
            }
            ActionIcon {
                visible: !win.media; glyph: "rotate_right"; label: win.ru ? "Повернуть" : "Rotate"
                onClicked: { win.fit(); win.rotationSteps++; }
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 1; height: 20; color: win.outline
            }
            ActionIcon {
                objectName: "queueToggle"
                glyph: win.media ? "queue_music" : "view_carousel"
                label: win.media ? (win.ru ? "Очередь" : "Queue") : (win.ru ? "Лента" : "Filmstrip")
                visible: win.media || win.many
                selected: win.media ? queue.opened : win.film
                onClicked: if (win.media) queue.open(); else prefs.showFilm = !prefs.showFilm
            }
            ActionIcon {
                glyph: "tune"; label: win.ru ? "Настройки" : "Settings"
                onClicked: win.optionsPage(0)
            }
            ActionIcon {
                glyph: win.full ? "fullscreen_exit" : "fullscreen"
                label: win.ru ? "Во весь экран" : "Fullscreen"
                onClicked: win.fullscreen()
            }
            ActionIcon {
                glyph: "close"; label: win.ru ? "Закрыть" : "Close"
                onClicked: win.close()
            }
        }
    }

    Item {
        id: stage
        objectName: "stage"
        // Hiding fullscreen controls must not resize libmpv's framebuffer.
        anchors {
            fill: parent
            topMargin: win.overlayVideo ? 0 : header.height
            bottomMargin: win.overlayVideo ? 0 : controls.height + rail.height
        }
        clip: true
        PhotoDeck {
            id: still
            anchors.fill: parent
            host: win
            turn: flip
        }
        MediaSurface {
            id: player
            objectName: "player"
            x: flip.shift
            width: parent.width; height: parent.height
            visible: win.media
            source: win.media ? win.photo.url : ""
            integrated: prefs.integrated
            previousAvailable: win.index > 0
            nextAvailable: win.index < win.photos.length-1
            onExternalVolume: level => { prefs.volume = Math.round(level*100); prefs.muted=false }
            onExternalRate: speed => prefs.rate = speed
            onNavigate: direction => flip.step(direction)
            onStarted: { win.sync(); restore(prefs.resume); play(prefs.autoPlay) }
            onReachedEnd: {
                if (prefs.loop) play(true)
                else if (prefs.nextVideo) {
                    for (let i=win.index+1;i<win.photos.length;i++)
                        if (win.photos[i].video || win.photos[i].audio) { win.go(i); break }
                }
            }
        }
        Rectangle {
            visible: win.photo.audio
            x: flip.shift; width: parent.width; height: parent.height
            color: win.paper
            Column {
                anchors.centerIn: parent; spacing: 16
                Text { text: "graphic_eq"; font.family: "Material Symbols Rounded"; font.pixelSize: 72; color: win.accent; anchors.horizontalCenter: parent.horizontalCenter }
                Text { text: win.photo.name; textFormat: Text.PlainText; color: win.ink; font.pixelSize: 20; width: Math.min(stage.width-80,implicitWidth); elide: Text.ElideMiddle }
            }
        }
        BusyIndicator {
            anchors.centerIn: parent
            running: win.media ? !player.loaded && !player.failure : still.status === Image.Loading
            visible: running
        }
        Text {
            anchors.centerIn: parent
            visible: win.media ? !!player.failure : still.status === Image.Error
            color: win.muted
            text: (win.ru ? "Не удалось открыть файл" : "Unable to open file") + (win.media ? " · " + player.failure : "")
        }
        PinchHandler {
            enabled: !win.media
            target: null
            onScaleChanged: delta => win.magnify(delta)
        }
        TapHandler {
            onDoubleTapped: win.media ? win.fullscreen() : win.zoom === 1 ? win.magnify(2) : win.fit()
            onSingleTapped: if (win.media) win.toggle()
            exclusiveSignals: TapHandler.SingleTap | TapHandler.DoubleTap
        }
        WheelHandler {
            target: null
            enabled: !win.media
            acceptedModifiers: Qt.ControlModifier
            acceptedDevices: PointerDevice.TouchPad | PointerDevice.Mouse
            onWheel: event => win.magnify(Math.pow(1.15, event.angleDelta.y / 120))
        }
        PageTurn {
            id: flip
            objectName: "turn"
            anchors.fill: parent
            current: win.index; items: win.photos
            prepared: still.prepared
            animate: prefs.animate
            onSelected: index => win.select(index)
        }
        ActionIcon {
            z: 60
            raised: true; width: 44; height: 44
            anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter }
            glyph: "chevron_left"; label: win.ru ? "Предыдущий файл" : "Previous file"
            visible: win.index > 0 && !win.hiddenBars
            onClicked: flip.step(-1)
        }
        ActionIcon {
            z: 60
            raised: true; width: 44; height: 44
            anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
            glyph: "chevron_right"; label: win.ru ? "Следующий файл" : "Next file"
            visible: win.index + 1 < win.photos.length && !win.hiddenBars
            onClicked: flip.step(1)
        }
    }

    Playlist { id: queue; host: win }
    ViewerSettings {
        id: options
        host: win; prefs: prefs; player: player
    }
    Rectangle {
        id: controls
        z: 2
        MouseArea { anchors.fill: parent }
        anchors { left: parent.left; right: parent.right; bottom: rail.top }
        height: win.media && !win.hiddenBars ? 81 : 0
        visible: height > 0
        color: win.panel
        HoverHandler { id: controller }
        Slider {
            id: timeline
            objectName: "timeline"
            Accessible.name: win.ru ? "Позиция воспроизведения" : "Playback position"
            anchors { top: parent.top; left: parent.left; right: parent.right; margins: 12; topMargin: 2 }
            height: 28
            from: 0; to: Math.max(0.1,player.duration)
            enabled: player.loaded && player.duration>0
            value: player.position
            live: false
            onMoved: if (!pressed) player.seek(value)
            onPressedChanged: if (!pressed && enabled) player.seek(visualPosition*to)
            palette.highlight: win.accent
            background: Rectangle {
                x: timeline.leftPadding; y: (timeline.height-height)/2
                height: 5; radius: 3; width: timeline.availableWidth
                color: win.outline
                Rectangle { width: timeline.visualPosition*parent.width; height: parent.height; radius: 3; color: win.accent }
            }
            handle: Rectangle { width: 14; height: 14; radius: 7; color: win.accent; x: timeline.leftPadding + timeline.visualPosition*(timeline.availableWidth-width); anchors.verticalCenter: parent.verticalCenter }
        }
        Row {
            anchors { left: parent.left; leftMargin: 16; top: timeline.bottom; topMargin: 2 }
            spacing: 4
            ActionIcon {
                glyph: player.paused || player.ended ? "play_arrow":"pause"; selected: true
                objectName: "play"
                label: win.ru ? "Воспроизведение" : "Playback"; onClicked: win.toggle()
            }
            ActionIcon { glyph: "replay"; label: "−" + prefs.jump; onClicked: win.skip(-1) }
            ActionIcon { glyph: "fast_forward"; label: "+" + prefs.jump; onClicked: win.skip(1) }
            Text {
                anchors.verticalCenter: parent.verticalCenter; color: win.ink
                text: win.time(timeline.pressed ? timeline.visualPosition*timeline.to : player.position) + "  /  " + win.time(player.duration)
                font { family: "Rubik"; pixelSize: win.tiny ? 12 : 14 }
            }
        }
        Row {
            anchors { right: parent.right; rightMargin: 16; top: timeline.bottom; topMargin: 2 }
            spacing: 4
            AbstractButton {
                width: 60; height: 36
                Accessible.name: win.ru ? "Скорость воспроизведения" : "Playback speed"
                contentItem: Text { text: prefs.rate+"×"; color: win.ink; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                onClicked: win.optionsPage(0)
            }
            ActionIcon {
                glyph: "subtitles"; selected: prefs.subtitles && player.tracks.some(t=>t.type==="sub" && t.active)
                label: win.ru ? "Субтитры" : "Subtitles"; onClicked: win.optionsPage(2)
            }
            ActionIcon {
                glyph: prefs.muted || !prefs.volume ? "volume_off" : prefs.volume<50 ? "volume_down":"volume_up"
                label: win.ru ? "Звук" : "Audio"; onClicked: prefs.muted = !prefs.muted
            }
            Slider {
                Accessible.name: win.ru ? "Громкость" : "Volume"
                visible: !win.tiny; width: 104; height: 36
                from: 0; to: 100; stepSize: 1
                value: prefs.muted ? 0 : prefs.volume
                palette.highlight: win.accent; palette.window: win.panel; palette.button: win.accent
                onMoved: { prefs.muted=false; prefs.volume=Math.round(value) }
            }
        }
    }

    Rectangle {
        id: rail
        anchors { bottom: parent.bottom; left: parent.left; right: parent.right }
        color: win.panel
        objectName: "rail"
        visible: !win.media
        height: !win.media && win.many && win.film && !win.hiddenBars ? 96 : 0
        clip: true
        Behavior on height { enabled: !win.media && prefs.animate; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        ListView {
            id: strip
            objectName: "filmstrip"
            anchors.centerIn: parent
            width: Math.min(parent.width - 30, win.photos.length * 74 + 18)
            height: 82
            orientation: ListView.Horizontal
            model: win.media ? [] : win.photos
            currentIndex: win.index
            reuseItems: true
            clip: true
            cacheBuffer: 150
            boundsBehavior: Flickable.StopAtBounds
            // The selected tile is 18px wider. Place its centre after the
            // delegates have been laid out, including the initial file.
            highlightFollowsCurrentItem: false
            function reveal(animate: bool): void {
                if (width <= 0 || currentIndex < 0)
                    return;
                cancelFlick();
                follow.stop();
                const offset = currentIndex * 74 + 46 - width / 2;
                const end = win.photos.length * 74 + 18 - width;
                const dest = originX + Math.max(0, Math.min(end, offset));
                if (animate && prefs.animate) {
                    follow.to = dest;
                    follow.start();
                } else {
                    contentX = dest;
                }
            }
            NumberAnimation {
                id: follow
                target: strip; property: "contentX"; duration: 190; easing.type: Easing.OutCubic
            }
            onMovementStarted: follow.stop()
            onCountChanged: if (count) Qt.callLater(() => reveal(false))
            onCurrentIndexChanged: Qt.callLater(() => reveal(true))
            onWidthChanged: Qt.callLater(() => reveal(false))
            Component.onCompleted: Qt.callLater(() => reveal(false))
            delegate: Item {
                id: tile
                required property int index
                required property var modelData
                readonly property bool active: tile.index === win.index
                height: 82
                width: active ? 92 : 74
                Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width - 6
                    height: tile.active ? 74 : 62
                    radius: 12
                    color: tile.active ? win.hoverPanel : win.raisedPanel
                    border.width: tile.active ? 2 : 0
                    border.color: win.accent
                    Behavior on height { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                    Rectangle {
                        id: mask
                        anchors.fill: parent
                        anchors.margins: tile.active ? 5 : 1
                        radius: tile.active ? 8 : 10
                        layer.enabled: true
                        visible: false
                    }
                    Item {
                        anchors.fill: mask
                        clip: true
                        opacity: tile.active || hover.hovered ? 1 : 0.68
                        Behavior on opacity { NumberAnimation { duration: 100 } }
                        layer.enabled: GraphicsInfo.api !== GraphicsInfo.Software
                        layer.effect: MultiEffect {
                            maskEnabled: true
                            maskSource: mask
                        }
                        Image {
                            anchors.fill: parent
                            asynchronous: true
                            autoTransform: true
                            fillMode: Image.PreserveAspectCrop
                            sourceSize: Qt.size(192, 192)
                            source: tile.modelData.poster
                        }
                    }
                    Rectangle {
                        visible: tile.modelData.video || tile.modelData.audio
                        width: 26; height: 26; radius: 13; anchors.centerIn: parent
                        color: "#aa000000"
                        Text { anchors.centerIn: parent; text: tile.modelData.video ? "play_arrow" : "music_note"; color:"white"; font.family:"Material Symbols Rounded"; font.pixelSize:18 }
                    }
                    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: win.go(tile.index) }
                    Accessible.role: Accessible.Button
                    Accessible.name: tile.modelData.name
                    Accessible.onPressAction: win.go(tile.index)
                }
            }
        }
    }
}
