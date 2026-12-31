import QtQuick
import "../../"
import "../../components/controls"

// On or off. The thumb stretches on its way across.
RimePressable {
    id: root
    property bool   checked: false
    property string label: ""
    signal toggled(bool value)

    implicitWidth: root.theme.px(40); implicitHeight: root.theme.px(24)
    width: implicitWidth; height: implicitHeight
    radius: height / 2
    hitMargin: root.theme.px(4)
    pressedScale: 1
    Accessible.role: Accessible.CheckBox
    Accessible.name: root.label
    Accessible.checkable: true
    Accessible.checked: root.checked
    Accessible.onToggleAction: if (root.interactive) root.activated()
    onActivated: root.toggled(!root.checked)

    Rectangle {
        anchors.fill: parent; radius: root.radius
        color: root.checked ? Theme.active : root.tint(Theme.surfaceSelected)
        Behavior on color { MotionColor { role: "state" } }
    }
    readonly property real _in: root.theme.px(3)
    readonly property real _thumb: root.height - 2 * root._in
    readonly property real _press: root.pressed && !Motion.reduced ? root.theme.px(4) : 0
    SpringFollower { id: left;  live: root.visible; role: root.checked ? "markerTrail" : "markerLead"
                     target: root.checked ? root.width - root._in - root._thumb - root._press : root._in }
    SpringFollower { id: right; live: root.visible; role: root.checked ? "markerLead" : "markerTrail"
                     target: root.checked ? root.width - root._in : root._in + root._thumb + root._press }
    Rectangle {
        x: left.value; width: Math.max(height, right.value - left.value)
        y: root._in; height: root._thumb; radius: height / 2
        color: root.checked ? Theme.onAccent : Theme.textSecondary
        Behavior on color { MotionColor { role: "state" } }
    }
    RimeFocusRing { target: root }
}
