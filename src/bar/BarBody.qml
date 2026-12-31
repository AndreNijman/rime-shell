import QtQuick
import "../"
import "../theme/spring.js" as S
import "plates.js" as Plates

// The black body of one panel: four springs (left, right, top, height) and the
// outline they make (plates.js). One tick a frame steps all four and publishes
// one snapshot; at rest there is no clock. It can be turned round at any
// moment and carries on from where it is, at the speed it has.
QtObject {
    id: root
    property string kind: "right"        // right | left | card | point | sheet
    property bool   edge: true           // hung from the screen's edge, not floating
    property real   k: 1
    property real   outW: 1
    property real   outH: 1
    property var    plate: ({ l: 0, r: 0, y: 0, h: 0 })     // the clock's plates
    property var    style: null          // their style and their group: a sheet parts into them
    property var    group: null
    property real   from: 0              // the pressed icon's middle, or the pointer
    property real   fromY: 0
    property real   w: 0                 // the panel's size
    property real   h: 0
    property bool   open: false
    property bool   ready: false         // the window has a frame on screen

    readonly property bool alive: root._alive
    readonly property var  frame: root._f        // {l, r, y, h, dl, dr, dy, dh}
    readonly property var  rest: Plates.rest(root.kind, root.edge, root.w, root.h, root.outW, root.outH, root.plate, root.k, root.from, root.fromY)
    readonly property var _paths: root._alive && root._f.h > 0 ? Plates.outline(root._f, root.kind, root.edge, root.outW, root.plate, root.k, root.style, root.group, root.rest.y) : ["", ""]
    readonly property string path: root._paths[0]
    readonly property string more: root._paths[1]        // the fillet at the screen's side, a card's neck
    readonly property bool moving: root._moving
    signal closed()

    property bool _alive: false
    property bool _moving: false
    property var  _f: ({ l: 0, r: 0, y: 0, h: 0, dl: 0, dr: 0, dy: 0, dh: 0 })
    property var  _home: null            // where this one goes back to

    onOpenChanged:  root._go()
    onReadyChanged: root._go()
    onRestChanged:  root._go()
    Component.onCompleted: root._go()

    function _go() {
        if (root.open) {
            if (!root._alive) {
                const s = Plates.start(root.kind, root.edge, root.from, root.plate, root.k, root.fromY)
                root._f = { l: s.l, r: s.r, y: s.y, h: s.h, dl: 0, dr: 0, dy: s.dy, dh: 0 }
                root._alive = true
            }
        } else if (!root._alive) return
        if (root.ready || !root.open) root._moving = true
    }
    // A new panel takes the body over from another place (its icon).
    onFromChanged: root._go()

    function _goal() { return root.open ? root.rest : Plates.home(root.kind, root.edge, root.from, root.plate, root.k, root.fromY) }
    function _step(dt) {
        const goal = root._goal(), roles = Plates.roles(root.kind, root.edge, root.open), was = root._f
        const now = { l: 0, r: 0, y: 0, h: 0, dl: 0, dr: 0, dy: 0, dh: 0 }
        let still = true
        for (let i = 0; i < 4; i++) {
            const q = ["l", "r", "y", "h"][i], p = Motion.spring(roles[i])
            const z = p.response > 0 ? S.step(was[q], was["d" + q], goal[q], p.response, p.damping, dt) : [goal[q], 0]
            const rests = S.atRest(z[0], z[1], goal[q], 0.1)
            now[q] = rests ? goal[q] : z[0]
            now["d" + q] = rests ? 0 : z[1]
            still = still && rests
        }
        root._f = now
        if (!root.open && (still || Plates.gone(root.kind, now, root.plate, root.k))) {
            root._moving = false
            root._alive = false
            root.closed()
        } else if (still) root._moving = false
    }

    property FrameAnimation _clock: FrameAnimation {
        running: root._moving
        onTriggered: root._step(Math.min(0.05, frameTime))
    }
}
