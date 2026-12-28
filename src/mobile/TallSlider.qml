import QtQuick
import "../"

// A bar filled from below, dragged from anywhere on it: it moves by as much as
// the finger does, so touching it never jumps the value.
Item {
    id: root

    readonly property ThemeSet theme: Phone.theme
    property real value: 0
    property string sign: ""
    property string name: ""
    property real floor: 0
    signal moved(real value)
    signal signTapped()

    property real _held: -1
    readonly property real shown: root._held >= 0 ? root._held : Math.max(0, Math.min(1, root.value))
    readonly property real _corner: Math.min(root.theme.px(PhoneLook.corner.card), root.width / 2)

    Accessible.role: Accessible.Slider
    Accessible.name: root.name + " " + Math.round(root.shown * 100) + "%"
    Accessible.onIncreaseAction: root.moved(Math.min(1, root.shown + 0.05))
    Accessible.onDecreaseAction: root.moved(Math.max(root.floor, root.shown - 0.05))

    Rectangle { anchors.fill: parent; radius: root._corner; color: PhoneLook.surface }
    Item {
        anchors.bottom: parent.bottom
        width: parent.width; height: parent.height * root.shown
        clip: true
        Rectangle { anchors.bottom: parent.bottom; width: root.width; height: root.height; radius: root._corner; color: PhoneLook.lit }
    }
    LineSign {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: root.theme.px(17) }
        width: root.theme.px(26); height: width; name: root.sign
        ink: root.shown * root.height > root.theme.px(30) ? PhoneLook.litInk : PhoneLook.ink
    }
    MouseArea {
        anchors.fill: parent
        preventStealing: true
        property real y0: 0
        property real v0: 0
        property bool dragged: false
        onPressed: m => { y0 = m.y; v0 = root.shown; dragged = false }
        onPositionChanged: m => {
            if (!dragged && Math.abs(m.y - y0) < root.theme.px(4)) return
            dragged = true
            root._held = Math.max(root.floor, Math.min(1, v0 + (y0 - m.y) / height))
            root.moved(root._held)
        }
        onReleased: m => { if (!dragged && m.y > height - root.theme.px(56)) root.signTapped(); letGo.restart() }
        onCanceled: root._held = -1
    }
    // The device answers a moment later; until then the bar stays where it was put.
    Timer { id: letGo; interval: 400; onTriggered: root._held = -1 }
}
