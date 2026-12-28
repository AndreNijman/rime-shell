import QtQuick
import "../"
import "../../"

// A row that is on or off. The whole row is the switch.
SetRow {
    id: root
    property bool on: false
    signal toggled()
    onTapped: root.toggled()
    Accessible.role: Accessible.CheckBox
    Accessible.checked: root.on

    Rectangle {
        width: root.theme.px(52); height: root.theme.px(32); radius: height / 2
        color: root.on ? PhoneLook.pageButton : PhoneLook.pageHigh
        Behavior on color { ColorAnimation { duration: Motion.state } }
        Rectangle {
            readonly property real inset: root.theme.px(4)
            width: root.pressing ? height * 1.2 : height; height: parent.height - 2 * inset; radius: height / 2
            y: inset; x: root.on ? parent.width - width - inset : inset
            color: root.on ? PhoneLook.pageButtonInk : PhoneLook.overArt
            Behavior on x { NumberAnimation { duration: Motion.state; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel } }
            Behavior on width { NumberAnimation { duration: Motion.pressIn } }
        }
    }
}
