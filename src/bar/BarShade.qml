import QtQuick
import "../"
import "ink.js" as Ink

// The soft shade under one part of the bar: light under black ink, dark under
// white, stronger where the wallpaper is busy (ink.js). Painted once per
// judgement and kept as a small texture.
Canvas {
    id: root
    property var    judgement: Ink.UNKNOWN
    property string side: "left"     // "left" | "right" | "middle": where it fades out

    property var painted: null       // the judgement on screen
    onJudgementChanged: requestPaint()
    onSideChanged: requestPaint()
    // A paint asked for while hidden is dropped: the old shade came back.
    onVisibleChanged: if (visible) requestPaint()
    onPaint: {
        root.painted = root.judgement
        const ctx = getContext("2d"), w = width, h = height
        ctx.reset()
        const a = Ink.shade(root.judgement), c = root.judgement.dark ? Theme.fixedLight : Theme.fixedBlack
        const down = ctx.createLinearGradient(0, 0, 0, h)
        down.addColorStop(0, Qt.alpha(c, a[0]))
        down.addColorStop(0.5, Qt.alpha(c, a[1]))
        down.addColorStop(1, Qt.alpha(c, a[2]))
        ctx.fillStyle = down
        ctx.fillRect(0, 0, w, h)
        const across = ctx.createLinearGradient(root.side === "right" ? w : 0, 0, root.side === "right" ? 0 : w, 0)
        const on = Qt.rgba(0, 0, 0, 1), off = Qt.rgba(0, 0, 0, 0)
        if (root.side === "middle") {
            across.addColorStop(0, off); across.addColorStop(0.2, on)
            across.addColorStop(0.8, on); across.addColorStop(1, off)
        } else {
            across.addColorStop(0, on); across.addColorStop(0.4, on); across.addColorStop(1, off)
        }
        ctx.globalCompositeOperation = "destination-in"
        ctx.fillStyle = across
        ctx.fillRect(0, 0, w, h)
    }
}
