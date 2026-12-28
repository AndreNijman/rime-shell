import QtQuick
import "../"
import "gestures.js" as Gestures

// A finger on this pulls Controls down, or, on them, pushes them back up. A tap
// does it too: not everyone can drag.
MouseArea {
    id: root

    property real y0: 0
    property bool was: false            // open, as the finger came
    property bool moved: false
    TouchSpeed {
        id: finger
        onLifted: (vx, vy) => {
            if (!root.moved) { MobileState.setShade(!root.was); return }
            const speed = vy / Phone.height
            if (root.was) MobileState.letShade(speed)
            else MobileState.setShade(Gestures.panelRelease(MobileState.shade, speed / MobileState.shadeReach), speed)
        }
    }

    preventStealing: true
    Accessible.role: Accessible.Button
    Accessible.name: MobileState.shadeOpen ? "Close Controls" : "Open Controls"
    Accessible.onPressAction: MobileState.setShade(!MobileState.shadeOpen)

    // On the glass, not on this item: it may be on what it is moving.
    function at(m) { return root.mapToItem(null, m.x, m.y).y }
    onPressed: m => { finger.mine = true; y0 = at(m); was = MobileState.shade > 0.5; moved = false }
    onPositionChanged: m => {
        const by = (at(m) - y0) / Phone.height
        if (!moved && Math.abs(by) * Phone.height < Phone.theme.px(6)) return
        moved = true
        if (root.was) MobileState.pushShade(-by); else MobileState.dragShade(by / MobileState.shadeReach)
    }
    onCanceled: { finger.mine = false; MobileState.setShade(was) }
}
