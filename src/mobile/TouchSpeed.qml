import QtQuick
import "../"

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

    onActiveChanged: if (active) { _speed = Qt.point(0, 0); _at = point.scenePosition; _seen = 0 } else rest.stop()
    onPointChanged: {
        if (!active) return
        const p = point.scenePosition
        if (p.x === _at.x && p.y === _at.y) return
        _seen += 1
        _speed = Qt.point(point.velocity.x, point.velocity.y)
        // A finger at rest still trembles.
        if (Math.abs(p.x - _at.x) + Math.abs(p.y - _at.y) < Phone.theme.px(2)) return
        _at = p
        rest.restart()
    }
    onGrabChanged: (transition, p) => {
        if (p.state !== EventPoint.Released || !root.mine) return
        root.mine = false
        const lay = p.timestamp - p.lastTimestamp > root.patience
        // Moves that arrived together were made into a few: too few to
        // take a speed from, so it is the whole way over the whole time.
        if (!lay && _seen < 5 && p.timeHeld > 0)
            _speed = Qt.point((p.scenePosition.x - p.scenePressPosition.x) / p.timeHeld,
                              (p.scenePosition.y - p.scenePressPosition.y) / p.timeHeld)
        root.lifted(lay ? 0 : _speed.x, lay ? 0 : _speed.y)
    }
    property Timer _rest: Timer { id: rest; interval: root.patience; onTriggered: root.stopped() }
}
