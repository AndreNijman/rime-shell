import QtQuick
import "../"

// A thick bar dragged from anywhere on it: it moves by as much as the finger
// does, so touching it never jumps the value.
Item {
    id: root

    readonly property ThemeSet theme: Phone.theme
    property real value: 0
    property string glyph: ""
    property string name: ""
    property real floor: 0
    height: root.theme.px(52)

    signal moved(real value)
    signal glyphTapped()

    property real _held: -1
    readonly property real shown: root._held >= 0 ? root._held : Math.max(0, Math.min(1, root.value))

    Accessible.role: Accessible.Slider
    Accessible.name: root.name + " " + Math.round(root.shown * 100) + "%"
    Accessible.onIncreaseAction: root.moved(Math.min(1, root.shown + 0.05))
    Accessible.onDecreaseAction: root.moved(Math.max(root.floor, root.shown - 0.05))

    Rectangle {
        anchors.fill: parent
        radius: height / 2; color: Theme.surfaceHigh
        Rectangle {
            width: parent.height + (parent.width - parent.height) * root.shown; height: parent.height
            radius: height / 2; color: Theme.active
            Behavior on width { enabled: root._held < 0; NumberAnimation { duration: Motion.valueFollow } }
        }
        Text {
            anchors { left: parent.left; leftMargin: root.theme.px(16); verticalCenter: parent.verticalCenter }
            text: root.glyph; color: Theme.onAccent
            font.family: Theme.fontIcon; font.pixelSize: root.theme.fs(20)
        }
    }
    MouseArea {
        anchors.fill: parent
        preventStealing: true
        property real x0: 0
        property real v0: 0
        property bool dragged: false
        onPressed: m => { x0 = m.x; v0 = root.shown; dragged = false }
        onPositionChanged: m => {
            if (!dragged && Math.abs(m.x - x0) < root.theme.px(4)) return
            dragged = true
            root._held = Math.max(root.floor, Math.min(1, v0 + (m.x - x0) / (width - height)))
            root.moved(root._held)
        }
        onReleased: m => { if (!dragged && m.x < height) root.glyphTapped(); letGo.restart() }
        onCanceled: root._held = -1
    }
    // The device answers a moment later; until then the bar stays where it was put.
    Timer { id: letGo; interval: 400; onTriggered: root._held = -1 }
}
