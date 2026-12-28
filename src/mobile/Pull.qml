import QtQuick
import "../"
import "gestures.js" as Gestures

// A finger that pulls a whole page up or down, wherever on it it came down, and
// how fast it was as it let go. A TouchSpeed beside it would not do: it hears
// nothing of a touch that a button has taken, and this takes it from the button.
DragHandler {
    id: root
    target: null
    xAxis.enabled: false
    grabPermissions: PointerHandler.CanTakeOverFromAnything
    signal pulled(real by)              // pixels down from where it began
    signal lifted(real vy)              // pixels a second, down

    property var _lately: []
    property bool _mine: false
    // Moves read a moment apart, after a slow frame, give a speed several times
    // too high: the middle one of the last three is not that one.
    onCentroidChanged: if (active && centroid.velocity.y !== 0) root._lately = [...root._lately.slice(-2), centroid.velocity.y]
    onActiveTranslationChanged: if (active) root.pulled(activeTranslation.y)
    onActiveChanged: if (active) { root._lately = []; root._mine = true }
                     // Taken away and not lifted.
                     else Qt.callLater(() => { if (root._mine) { root._mine = false; root.lifted(0) } })
    onGrabChanged: (transition, p) => {
        if (p.state !== EventPoint.Released || !root._mine) return
        root._mine = false
        // The one move of a flick between two slow frames makes this active, and
        // there is no second one to say how far it went.
        root.pulled(p.scenePosition.y - p.scenePressPosition.y)
        const lay = p.timestamp - p.lastTimestamp > 90
        // Too few moves to take a speed from: the whole way over the whole time.
        root.lifted(lay ? 0 : root._lately.length === 3 ? Gestures.middle(root._lately)
                      : p.timeHeld > 0 ? (p.scenePosition.y - p.scenePressPosition.y) / p.timeHeld : 0)
    }
}
