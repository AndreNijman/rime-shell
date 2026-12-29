import QtQuick
import "../"
import "dimming.js" as Dim

// The wallpaper: one picture behind the lock, the PIN pad and home, over the whole
// screen. It never moves and never fades. Rime's own is dimmed already. Any other
// is dimmed where white words stand on it, as much as that part of it needs
// (dimming.js) and no more, and then kept as one picture, so that it costs what
// Rime's own does.
Item {
    id: root
    readonly property bool ready: PhoneLook.own
    readonly property string wall: PhoneLook.layer("")
    readonly property var dim: root.ready ? [] : Dimming.of(root.wall)

    layer.enabled: !root.ready && root.dim.length > 0 && !Phone.painted

    Rectangle { anchors.fill: parent; color: PhoneLook.backdrop; visible: picture.status !== Image.Ready }
    Image {
        id: picture
        anchors.fill: parent
        source: root.wall
        sourceSize: Phone.pixels(Phone.width, Phone.height)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }
    // A small copy, looked at once for each wallpaper.
    Loader {
        id: measure
        z: -1
        active: !root.ready && root.wall !== "" && Dimming.wall !== root.wall && picture.status === Image.Ready
        sourceComponent: Canvas {
            id: small
            width: 48; height: 7 * Dim.BANDS
            renderTarget: Canvas.Image
            Component.onCompleted: if (isImageLoaded(root.wall)) requestPaint(); else loadImage(root.wall)
            onImageLoaded: requestPaint()
            onPaint: {
                if (!isImageLoaded(root.wall)) return
                const c = getContext("2d"), s = Math.max(width / picture.implicitWidth, height / picture.implicitHeight)
                const w = picture.implicitWidth * s, h = picture.implicitHeight * s
                c.drawImage(root.wall, (width - w) / 2, (height - h) / 2, w, h)
                const edges = Dim.edges(c.getImageData(0, 0, width, height).data, width, height), wall = root.wall
                Qt.callLater(() => Dimming.keep(wall, edges))       // this is gone then
            }
        }
    }
    Repeater {
        model: Math.max(0, root.dim.length - 1)
        Rectangle {
            required property int index
            readonly property real each: root.height / (root.dim.length - 1)
            y: Math.round(index * each); width: root.width; height: Math.round((index + 1) * each) - y
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.alpha(PhoneLook.veil, root.dim[index]) }
                GradientStop { position: 1; color: Qt.alpha(PhoneLook.veil, root.dim[index + 1]) }
            }
        }
    }
}
