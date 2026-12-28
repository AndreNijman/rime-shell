import QtQuick
import "../"
import "gestures.js" as Gestures

// How fast the finger on its parent is moving, beside the MouseArea that
// handles it. From the touch events' own times: a frame that took long must not
// turn a flick into a stop, or a stop into a flick, as timing it here would.
//
// Decide in onLifted, not in the MouseArea's onReleased: only then is it known
// how long the finger lay still before it was lifted.
PointHandler {
    id: root
    target: null
    readonly property int patience: 90
    // This handler only watches, so it also sees touches that are somebody
    // else's. The MouseArea says which are its own; without that, no lifted.
    property bool mine: false
    // It has not moved for a moment, and is still down.
    signal stopped()
    // Pixels per second, right and down.
    signal lifted(real vx, real vy)

    property point _at: Qt.point(0, 0)
    property point _speed: Qt.point(0, 0)
    property int _seen: 0
    property var _lately: []

    onActiveChanged: if (active) { _speed = Qt.point(0, 0); _at = point.scenePosition; _seen = 0; _lately = [] } else { rest.stop(); sure.stop() }
    onPointChanged: {
        if (!active) return
        const p = point.scenePosition
        if (p.x === _at.x && p.y === _at.y) return
        _seen += 1
        // Moves read a moment apart, after a slow frame, give a speed several
        // times too high: the middle one of the last three is not that one.
        // Two of the same millisecond are said to have none, and count as nothing.
        const v = point.velocity
        if (v.x !== 0 || v.y !== 0) root._lately = [...root._lately.slice(-2), Qt.point(v.x, v.y)]
        if (root._lately.length > 0)
            _speed = Qt.point(Gestures.middle(root._lately.map(v => v.x)), Gestures.middle(root._lately.map(v => v.y)))
        // A finger at rest still trembles.
        if (Math.abs(p.x - _at.x) + Math.abs(p.y - _at.y) < Phone.theme.px(2)) return
        _at = p
        sure.stop()
        rest.restart()
    }
    onGrabChanged: (transition, p) => {
        if (p.state !== EventPoint.Released || !root.mine) return
        root.mine = false
        const lay = p.timestamp - p.lastTimestamp > root.patience
        // Moves that arrived together were made into a few: too few to
        // take a speed from, so it is the whole way over the whole time.
        if (!lay && (_seen < 5 || root._lately.length < 3) && p.timeHeld > 0)
            _speed = Qt.point((p.scenePosition.x - p.scenePressPosition.x) / p.timeHeld,
                              (p.scenePosition.y - p.scenePressPosition.y) / p.timeHeld)
        root.lifted(lay ? 0 : _speed.x, lay ? 0 : _speed.y)
    }
    property Timer _rest: Timer { id: rest; interval: root.patience - sure.interval; onTriggered: sure.start() }
    // After a slow frame the time is up before the finger's moves have been
    // read: they get their turn first, or a flick would be a stop.
    property Timer _sure: Timer { id: sure; interval: 40; onTriggered: root.stopped() }
}
