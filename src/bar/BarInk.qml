import QtQuick
import Quickshell
import "../"
import "../services"
import "ink.js" as Ink

// Which ink reads on the wallpaper behind each part of the bar. The picture is
// decoded small, read once, and put away again: once per wallpaper and output
// size, never per frame. `inkLeft`, `inkRight` and `inkMiddle` are ink.js judgements.
Item {
    id: root
    required property real outW
    required property real outH
    required property real barH
    required property real sideW     // how much of each end is written on
    required property real midW

    property var inkLeft:   Ink.UNKNOWN
    property var inkRight:  Ink.UNKNOWN
    property var inkMiddle: Ink.UNKNOWN

    readonly property string wall: WallpaperService.currentWall
    readonly property string _still: "file://" + Quickshell.env("HOME") + "/.curr_wall_static.jpg"
    readonly property string key: [root.wall, root.outW, root.outH, root.barH].join("|")
    property var _known: ({})
    property bool _fallback: false

    onKeyChanged: later.restart()
    Timer { id: later; interval: 0; onTriggered: root._read() }     // goes with this item; a callLater would not
    Component.onCompleted: root._read()
    // A video or a live wallpaper has no picture of its own; the still made of
    // it is written while it is being applied.
    Connections {
        target: WallpaperService
        function onApplyingChanged() { if (!WallpaperService.applying && root._fallback) root._start(true) }
    }

    function _read() {
        if (root.outW < 1 || root.outH < 1) return
        const known = root._known[root.key]
        if (known) { root._set(known); return }
        root._start(root.wall === "")
    }
    function _start(still) {
        reader.active = false
        root._fallback = still
        reader.active = true
    }
    function _set(j) { root.inkLeft = j[0]; root.inkRight = j[1]; root.inkMiddle = j[2] }
    function _done(j) {
        root._set(j)
        if (!root._fallback) root._known[root.key] = j
        Qt.callLater(function () { reader.active = false })
    }
    function _failed() {
        if (!root._fallback) Qt.callLater(root._start, true)
        else root._done([Ink.UNKNOWN, Ink.UNKNOWN, Ink.UNKNOWN])
    }

    Loader {
        id: reader
        active: false
        sourceComponent: Canvas {
            id: canvas
            readonly property int cw: 320
            readonly property int ch: 6
            width: cw; height: ch
            opacity: 0
            renderTarget: Canvas.Image
            renderStrategy: Canvas.Immediate
            readonly property string file: root._fallback ? root._still
                                         : "file://" + root.wall.split("/").map(encodeURIComponent).join("/")

            // Decoded off this thread, at 640 px across. By address: an Image
            // item handed to drawImage draws nothing (Qt 6.12).
            Component.onCompleted: loadImage(file, Qt.size(640, 0))
            onImageLoaded: requestPaint()
            onPaint: {
                if (isImageError(file)) { root._failed(); return }
                if (!isImageLoaded(file)) return
                const ctx = getContext("2d"), whole = ctx.createImageData(file)
                const s = Ink.strip(whole.width, whole.height, root.outW, root.outH, root.barH)
                ctx.clearRect(0, 0, cw, ch)
                ctx.drawImage(file, s.x, s.y, s.w, s.h, 0, 0, cw, ch)
                const px = ctx.getImageData(0, 0, cw, ch).data
                unloadImage(file)
                const at = v => Math.round(v * cw / root.outW)
                const side = at(root.sideW), mid = at(root.midW / 2)
                root._done([Ink.judge(px, cw, ch, 0, side), Ink.judge(px, cw, ch, cw - side, cw),
                            Ink.judge(px, cw, ch, cw / 2 - mid, cw / 2 + mid)])
            }
        }
    }
}
