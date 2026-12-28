import QtQuick
import QtQuick.Window
import "../../"

// A screenshot without the empty edge many come with: a window's shadow is part
// of its maker's picture, and leaves a gap where the picture should end. It is
// laid over the whole of this item from its top, so what does not fit is cut
// off below, or evenly at the sides. `shape` is its width over its height, of
// what is left of it.
Item {
    id: root
    property var shot: null             // { url, width, height }, the sizes 0 when nobody said
    property int fine: 0                // how high to load it, 0 for as wide as this is
    readonly property alias status: picture.status
    readonly property real shape: root._whole * root._box.width / root._box.height
    readonly property real _whole: picture.status === Image.Ready ? picture.implicitWidth / picture.implicitHeight : root.shot && root.shot.width > 0 && root.shot.height > 0 ? root.shot.width / root.shot.height : 0.5
    property rect _box: Qt.rect(0, 0, 1, 1)
    property bool _seen: false
    clip: true

    Image {
        id: picture
        // Large enough for what is not empty of it to fill this.
        readonly property real fit: Math.max(root.width / (root._box.width * root._whole), root.height / root._box.height)
        height: fit; width: fit * root._whole
        x: (root.width - width * root._box.width) / 2 - width * root._box.x; y: -height * root._box.y
        source: root.shot ? root.shot.url : ""
        sourceSize: root.fine > 0 ? Qt.size(0, root.fine) : Qt.size(Math.ceil(root.width * Screen.devicePixelRatio), 0)
        asynchronous: true; smooth: true; mipmap: true
        onSourceChanged: { root._box = Qt.rect(0, 0, 1, 1); root._seen = false }
    }
    Rectangle { anchors.fill: parent; visible: !root._seen; color: PhoneLook.pageRaised }
    // Looked at once, along the middle both ways, and gone again.
    Loader {
        active: picture.status === Image.Ready && !root._seen
        sourceComponent: Canvas {
            id: glass
            property var small: null        // the picture as drawn, not fetched again
            width: 256; height: 256; opacity: 0
            Component.onCompleted: {
                if (!picture.grabToImage(got => { glass.small = got; glass.loadImage(got.url); glass.requestPaint() }, Qt.size(256, 256))) root._seen = true
            }
            onPaint: {
                if (small === null || !isImageLoaded(small.url)) return
                const c = getContext("2d")
                c.clearRect(0, 0, 256, 256); c.drawImage(small.url, 0, 0, 256, 256)
                const across = c.getImageData(0, 128, 256, 1).data, down = c.getImageData(128, 0, 1, 256).data
                function ends(line) {
                    let a = 0, b = 255
                    while (a < 64 && line[4 * a + 3] < 250) a++
                    while (b > 191 && line[4 * b + 3] < 250) b--
                    // Nothing solid there: leave it as it is.
                    return a === 64 || b === 191 ? [0, 1] : [a / 256, (b + 1 - a) / 256]
                }
                const h = ends(across), v = ends(down)
                Qt.callLater(() => { root._box = Qt.rect(h[0], v[0], h[1], v[1]); root._seen = true })
            }
        }
    }
}
