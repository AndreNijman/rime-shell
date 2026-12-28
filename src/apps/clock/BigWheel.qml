import QtQuick
import "../../"
import "../../mobile"

// A number in Rime's tall digits that a finger turns: a drag up counts on, a tap in the lower half goes one further and
// in the upper half one back. Only the number itself is there at rest.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property int many: 60
    property string name: ""
    property var words: i => String(i).padStart(2, "0")
    property real wide: height * 0.36
    property real stroke: height * 0.09
    property real gap: height * 0.05
    property bool toRight: false          // stands against its right side, for a number that may be one digit
    readonly property int value: root.wrap(Math.round(root.at))
    // Where it is turned to; whole when it stands still, and past either end of the numbers when it has gone round.
    property real at: 0
    implicitWidth: 2 * root.wide + root.gap
    clip: true

    function wrap(i) { return (i % root.many + root.many) % root.many }
    function set(i) { turn.stop(); root.at = i }
    function turnTo(to, long) {
        turn.stop()
        if (Motion.reduced) { root.at = Math.round(to); return }
        turn.to = Math.round(to); turn.duration = long; turn.start()
    }
    // Shows that it turns: the number comes from the one before it.
    function arrive(i) { root.at = Motion.reduced ? i : i - 1; root.turnTo(i, 420) }
    NumberAnimation { id: turn; target: root; property: "at"; easing.type: Easing.BezierSpline; easing.bezierCurve: Look.soft }

    Accessible.role: Accessible.SpinBox
    Accessible.name: root.name + ", " + root.words(root.value)
    Accessible.onIncreaseAction: root.turnTo(Math.round(root.at) + 1, 260)
    Accessible.onDecreaseAction: root.turnTo(Math.round(root.at) - 1, 260)

    Repeater {
        // The number and the one it is turning to.
        model: 2
        Digits {
            required property int index
            readonly property int row: Math.floor(root.at) + index
            readonly property real off: row - root.at
            visible: Math.abs(off) < 0.999
            x: root.toRight ? root.width - width : 0; y: off * height; height: root.height
            opacity: 1 - Math.abs(off)
            wide: root.wide; stroke: root.stroke; gap: root.gap
            text: root.words(root.wrap(row))
        }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        preventStealing: true
        readonly property real step: root.theme.px(34)      // a finger's way from one number to the next
        property real from: 0
        property real began: 0
        property bool moved: false
        property real speed: 0
        property real last: 0
        property real then: 0
        onPressed: e => { turn.stop(); from = e.y; began = root.at; moved = false; speed = 0; last = e.y; then = Date.now() }
        onPositionChanged: e => {
            if (!moved && Math.abs(e.y - from) < root.theme.px(6)) return
            if (!moved) { moved = true; from = e.y }
            const now = Date.now(), took = now - then
            if (took > 0) { speed = 0.6 * (e.y - last) / took + 0.4 * speed; last = e.y; then = now }
            root.at = began + (from - e.y) / step
        }
        onReleased: e => {
            // Held still before it was let go: that is where it stays.
            if (moved) root.turnTo(root.at - (Date.now() - then > 80 ? 0 : speed * 180) / step, 420)
            else root.turnTo(Math.round(began) + (e.y > height / 2 ? 1 : -1), 260)
        }
        onCanceled: root.turnTo(root.at, 260)
    }
}
