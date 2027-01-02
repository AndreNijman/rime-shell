import QtQuick
import "../"
import "../components"
import "../components/controls"
import "state"

// One target in the bar's sides: at least 32 wide and as tall as the bar, so
// the pointer can be thrown at the screen's edge. It draws nothing at rest;
// pointed at, pressed or open it lays a faint shade of its own ink behind
// itself. Its children are the content, set in a row.
RimePressable {
    id: root

    property color  ink: Theme.textPrimary
    property string label: ""
    property string tip: root.label
    property bool   open: false
    property bool   plain: false    // on a plate: no shade behind it
    property real   minWidth: root.theme.px(32)
    property real   pad: root.theme.px(7)
    property real   gap: root.theme.px(6)
    default property alias content: row.data

    implicitWidth:  Math.max(root.minWidth, row.implicitWidth + 2 * root.pad)
    implicitHeight: root.theme.px(BarState.style.bar)
    height: implicitHeight
    radius: Math.max(0, Math.round(root.theme.cornerRadius * 0.47))
    pressedScale: Motion.reduced ? 1 : 0.94
    focusOnPress: false
    Accessible.name: root.label

    Rectangle {
        anchors.fill: parent
        anchors.topMargin: root.theme.px(4); anchors.bottomMargin: root.theme.px(4)
        anchors.leftMargin: 1; anchors.rightMargin: 1
        radius: root.radius
        color: root.ink
        visible: !root.plain
        opacity: root.pressed ? 0.22 : root.open ? 0.18 : root.hovered ? 0.14 : 0
        Behavior on opacity { MotionFade { role: "hover" } }
    }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: root.gap
    }
    RimeFocusRing { target: root }
    BarTooltip {
        target: root
        text: root.tip
        shown: root.tip !== "" && root.hovered && !root.pressed && !root.open
    }
}
