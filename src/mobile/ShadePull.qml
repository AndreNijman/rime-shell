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
    TouchSpeed {
        id: finger
        onLifted: (vx, vy) => {
            if (!root.moved) { MobileState.setShade(root.from < 0.5); return }
            const speed = vy / Phone.height
            MobileState.setShade(Gestures.panelRelease(MobileState.shade, speed, root.from > 0.5), speed)
        }
    }
    readonly property real reach: Phone.height * MobileState.shadeReach

    preventStealing: true
    Accessible.role: Accessible.Button
    Accessible.name: MobileState.shadeOpen ? "Close quick settings" : "Open quick settings"
    Accessible.onPressAction: MobileState.setShade(!MobileState.shadeOpen)

    // On the glass, not on this item: it may be on the shade it is moving.
    function at(m) { return root.mapToItem(null, m.x, m.y).y }
    onPressed: m => { finger.mine = true; y0 = at(m); from = MobileState.shade; moved = false }
    onPositionChanged: m => {
        const y = at(m)
        if (!moved && Math.abs(y - y0) < Phone.theme.px(6)) return
        moved = true
        MobileState.dragShade(from + (y - y0) / reach)
    }
    onCanceled: { finger.mine = false; MobileState.setShade(from > 0.5) }
}
