import QtQuick
import "../"

// SuperDrag — SUPER+drag for a window the shell draws itself.
//
// Settings and the notepad are layer surfaces, which no compositor moves, so
// they move themselves. Laid over the whole window, above its controls: with
// SUPER held a press anywhere on it is the start of a move, as on any other
// window, and every other press goes on to what is underneath.
//
// Hyprland binds SUPER+drag itself and would move the window behind; it is told
// where these windows are (CompositorService.placeShellWindow).
MouseArea {
    id: drag

    // What the window moves over: an item that stays where it is.
    required property Item ground

    // Moves are followed only while this holds: a window that cannot move yet
    // (Notepad, resting) turns it on once it can.
    property bool ready: true

    // SUPER was down for this press.
    property bool held: false

    // The window's top left corner belongs here now, on `ground`.
    signal moved(real x, real y)
    // The button came up after a move.
    signal dropped()

    property point _from
    property bool _moving: false

    function begin(x, y) { drag._from = Qt.point(x, y); drag._moving = false }
    function follow(x, y) {
        const p = drag.mapToItem(drag.ground, x, y)
        drag._moving = true
        drag.moved(p.x - drag._from.x, p.y - drag._from.y)
    }
    function finish() {
        if (drag._moving) drag.dropped()
        drag._moving = false
    }

    // Without a shape of its own it leaves the pointer to what is underneath.
    cursorShape: drag._moving ? Qt.ClosedHandCursor : undefined

    onPressed: mouse => {
        const told = CompositorService.takeSuperPress()
        drag.held = (told || (mouse.modifiers & Qt.MetaModifier) !== 0) && mouse.button === Qt.LeftButton
        drag.begin(mouse.x, mouse.y)
        if (!drag.held) mouse.accepted = false
    }
    onPositionChanged: mouse => { if (drag.held && drag.ready) drag.follow(mouse.x, mouse.y) }
    onReleased: drag.finish()
    onCanceled: drag.finish()
}
