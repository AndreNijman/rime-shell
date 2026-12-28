import QtQuick
import "../"
import "../components"

// A value a finger can hold and then let go of: while held it is where the
// finger put it, and from there it runs to its rest at the speed it had
// (components/Spring.qml). With Reduce Motion it is simply there.
Spring {
    id: root
    property string role: "surfaceOpen"
    readonly property var how: Motion.spring(root.role)
    response: root.how.response
    dampingFraction: root.how.damping

    function hold(v) { root.target = v; root.snap() }
    // Moved without being let go: the target, and any speed, stay.
    function shift(by) { root.value += by }
    // speed: per second, in the value's own unit. Left out, the speed it has.
    function run(to, speed) {
        if (speed !== undefined) root.velocity = speed
        else if (!root.running) root.velocity = 0
        // Spring starts on a change of target; this one may be its target already.
        if (root.target === to) root.target = root.value
        root.target = to
        if (!root.running) root.velocity = 0
        else if (!(root.response > 0)) { root.snap(); root.settled() }
    }
}
