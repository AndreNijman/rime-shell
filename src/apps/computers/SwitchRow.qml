import QtQuick
import "../kit"
import "../../"
import "../../mobile"

// A row that is on or off. The whole row is the switch.
Row2 {
    id: root
    property bool on: false
    opens: false
    Accessible.role: Accessible.CheckBox
    Accessible.checked: root.on
    Rectangle {
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        width: root.theme.px(52); height: root.theme.px(32); radius: height / 2
        color: root.on ? PhoneLook.pageButton : PhoneLook.pageHigh
        Rectangle {
            readonly property real inset: root.theme.px(4)
            width: height; height: parent.height - 2 * inset; radius: height / 2
            y: inset; x: root.on ? parent.width - width - inset : inset
            color: root.on ? PhoneLook.pageButtonInk : PhoneLook.pageInk
            Behavior on x { NumberAnimation { duration: Motion.state; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel } }
        }
    }
}
