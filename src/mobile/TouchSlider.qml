import QtQuick
import "../"

// A thick bar dragged from anywhere on it: it moves by as much as the finger
// does, so touching it never jumps the value.
Item {
    id: root

    readonly property ThemeSet theme: Phone.theme
    property real value: 0
    property string glyph: ""
    property string sign: ""            // or one of Rime's own (LineSign)
    property real corner: root.height / 2
    property string name: ""
    property real floor: 0
    property string says: ""            // the value, at the right end
    property color track: PhoneLook.raised
    property color fill: PhoneLook.lit
    property color ink: PhoneLook.litInk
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
        radius: root.corner; color: root.track
        Rectangle {
            width: parent.height + (parent.width - parent.height) * root.shown; height: parent.height
            radius: root.corner; color: root.fill
            // On a bar with small corners it ends straight, until it is full.
            topRightRadius: root.corner < height / 2 ? Math.max(0, root.corner - (parent.width - width)) : radius
            bottomRightRadius: topRightRadius
            Behavior on width { enabled: root._held < 0; NumberAnimation { duration: Motion.valueFollow } }
        }
        Text {
            anchors { left: parent.left; leftMargin: root.theme.px(16); verticalCenter: parent.verticalCenter }
            text: root.glyph; color: root.ink
            font.family: Theme.fontIcon; font.pixelSize: root.theme.fs(20)
        }
        LineSign {
            visible: root.sign !== ""; name: root.sign; ink: root.ink; line: 1.9
            width: root.theme.px(22); height: width; x: root.theme.px(15); anchors.verticalCenter: parent.verticalCenter
        }
        Text {
            anchors { right: parent.right; rightMargin: root.theme.px(18); verticalCenter: parent.verticalCenter }
            text: root.says; color: root.ink
            font.family: Theme.fontMono; font.pixelSize: root.theme.fs(PhoneLook.text.small)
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
