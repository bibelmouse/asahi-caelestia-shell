pragma ComponentBehavior: Bound
import QtQuick

Item {
    id: deck
    objectName: "picture"
    required property var host
    required property PageTurn turn
    readonly property int current: host.index
    readonly property int candidate: turn.candidate
    readonly property var pages: [first, second, third]
    readonly property var front: pages.find(p => p.number === current)
    readonly property var side: pages.find(p => p.number === candidate)
    readonly property int status: front?.status ?? Image.Null
    readonly property bool prepared: !valid(candidate) || !!host.photos[candidate].video
        || !!host.photos[candidate].audio || side?.status === Image.Ready || side?.status === Image.Error
    readonly property alias pan: pan
    property bool initialized: false

    function valid(i: int): bool { return i >= 0 && i < host.photos.length }

    // Keep the incoming Image and its texture in place when it becomes current.
    // A distant thumbnail selection can evict a neighbour, never the active file.
    function arrange(): void {
        if (!initialized) return
        const wanted = [current]
        for (const i of [candidate, current + 1, current - 1])
            if (wanted.length < 3 && valid(i) && !wanted.includes(i)) wanted.push(i)
        const free = pages.filter(p => !wanted.includes(p.number))
        for (const i of wanted)
            if (!pages.some(p => p.number === i)) free.shift().number = i
        for (const p of free) p.number = -1
    }
    Component.onCompleted: { initialized = true; arrange() }
    onCurrentChanged: arrange()
    onCandidateChanged: arrange()

    // A shared drag target retains the viewer's zoom and rotation controls.
    Item {
        id: pan
        width: deck.width
        height: deck.height
        readonly property bool turned: deck.host.rotationSteps % 2 !== 0
        readonly property real imageWidth: deck.front?.paintedWidth ?? 0
        readonly property real imageHeight: deck.front?.paintedHeight ?? 0
        readonly property real limitX: Math.max(0, ((turned ? imageHeight : imageWidth) * deck.host.zoom - width) / 2)
        readonly property real limitY: Math.max(0, ((turned ? imageWidth : imageHeight) * deck.host.zoom - height) / 2)
    }
    DragHandler {
        target: pan
        enabled: !deck.host.media && deck.host.zoom > 1
        xAxis.minimum: -pan.limitX; xAxis.maximum: pan.limitX
        yAxis.minimum: -pan.limitY; yAxis.maximum: pan.limitY
        cursorShape: active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
    }

    component Page: Item {
        id: page
        property int number: -1
        readonly property var entry: deck.valid(number) ? deck.host.photos[number] : null
        readonly property bool primary: number === deck.current
        readonly property bool incoming: number === deck.candidate
        readonly property bool turned: primary && pan.turned
        readonly property alias status: photo.status
        readonly property alias paintedWidth: photo.paintedWidth
        readonly property alias paintedHeight: photo.paintedHeight
        width: deck.width
        height: deck.height
        visible: !!entry && (primary ? !deck.host.media : incoming && deck.turn.shift !== 0)
        x: deck.turn.shift + (primary ? 0 : number > deck.current ? width : -width)
        clip: primary && deck.host.zoom > 1
        Item {
            width: page.turned ? page.height : page.width
            height: page.turned ? page.width : page.height
            x: (page.width - width) / 2 + (page.primary ? pan.x : 0)
            y: (page.height - height) / 2 + (page.primary ? pan.y : 0)
            rotation: page.primary ? deck.host.rotationSteps * 90 : 0
            scale: page.primary ? deck.host.zoom : 1

            Image {
                id: photo
                anchors.fill: parent
                asynchronous: true
                cache: false
                autoTransform: true
                fillMode: Image.PreserveAspectFit
                // Retina's long side is 2560 px. Do not decode three 4K files.
                sourceSize: Qt.size(2560, 2560)
                source: !page.entry || (page.entry.video && !page.incoming) ? "" : page.entry.poster
                visible: motion.status !== Image.Ready && detail.status !== Image.Ready
            }
            Image {
                id: detail
                anchors.fill: parent
                asynchronous: true
                cache: false
                autoTransform: true
                fillMode: Image.PreserveAspectFit
                sourceSize: Qt.size(4096, 4096)
                source: page.primary && !deck.host.media && deck.host.zoom > 1
                    && !page.entry?.animated ? page.entry.url : ""
            }
            AnimatedImage {
                id: motion
                anchors.fill: parent
                cache: false
                asynchronous: true
                fillMode: Image.PreserveAspectFit
                source: page.primary && page.entry?.animated ? page.entry.url : ""
                playing: page.primary && deck.host.visible && !!page.entry?.animated
            }
        }
        Text {
            anchors.centerIn: parent
            visible: !!page.entry?.audio
            text: "music_note"; color: deck.host.muted
            font.family: "Material Symbols Rounded"; font.pixelSize: 64
        }
    }
    Page { id: first }
    Page { id: second }
    Page { id: third }
}
