import QtQuick
import "../"

// Whether something is up, faded: `value` goes to 1 while `on` and to 0 while
// not. What makes room for it waits for `gone` before it closes in on it.
QtObject {
    id: root
    property bool on: false
    property real value: 0
    readonly property bool gone: root.value < 0.02
    readonly property bool running: root._run.running
    property bool _born: false
    readonly property NumberAnimation _run: NumberAnimation {
        target: root; property: "value"
        easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.effects
    }
    onOnChanged: {
        if (!root._born) return
        root._run.stop()
        root._run.to = root.on ? 1 : 0
        root._run.duration = Motion.fadeOut
        root._run.start()
    }
    Component.onCompleted: { root.value = root.on ? 1 : 0; root._born = true }
}
