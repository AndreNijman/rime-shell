import QtQuick
import "../"
import "gestures.js" as Gestures

// A finger on this pulls the shade down (or, on the open shade, pushes it back
// up). A tap opens it too: not everyone can drag.
MouseArea {
    id: root

    property real y0: 0
    property real from: 0
    property bool moved: false
    property var trail: []
    readonly property real reach: Phone.height * 0.55

    preventStealing: true
    Accessible.role: Accessible.Button
    Accessible.name: MobileState.shadeOpen ? "Close quick settings" : "Open quick settings"
    Accessible.onPressAction: MobileState.setShade(!MobileState.shadeOpen)

    // On the glass, not on this item: it may be on the shade it is moving.
    function at(m) { return root.mapToItem(null, m.x, m.y).y }
    onPressed: m => { y0 = at(m); from = MobileState.shade; moved = false; trail = [{ t: Date.now(), y: y0 }] }
    onPositionChanged: m => {
        const now = Date.now(), y = at(m)
        trail = trail.filter(p => now - p.t < 90).concat([{ t: now, y: y }])
        if (!moved && Math.abs(y - y0) < Phone.theme.px(6)) return
        moved = true
        MobileState.dragShade(from + (y - y0) / reach)
    }
    onReleased: m => {
        if (!moved) { MobileState.setShade(from < 0.5); return }
        const a = trail[0], b = trail[trail.length - 1]
        const speed = trail.length < 2 ? 0 : (b.y - a.y) / Math.max(1, b.t - a.t) * 1000 / Phone.height
        MobileState.setShade(Gestures.panelRelease(MobileState.shade, speed, from > 0.5))
    }
    onCanceled: MobileState.setShade(from > 0.5)
}
