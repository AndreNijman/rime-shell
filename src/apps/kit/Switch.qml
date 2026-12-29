import QtQuick
import "../../"
import "../../mobile"

// On or off, as drawn. What it stands on is what is pressed.
Rectangle {
    id: root
    property bool on: false
    property color lit: PhoneLook.pageButton
    property color litInk: PhoneLook.pageButtonInk
    property color off: PhoneLook.switchOff
    property color offInk: PhoneLook.navLit
    width: Phone.theme.px(54); height: Phone.theme.px(32); radius: height / 2
    color: root.on ? root.lit : root.off
    Behavior on color { ColorAnimation { duration: Motion.softSwitch; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.soft } }
    Rectangle {
        readonly property real around: Phone.theme.px(4)
        width: height; height: parent.height - 2 * around; radius: height / 2
        y: around; x: root.on ? parent.width - width - around : around
        color: root.on ? root.litInk : root.offInk
        Behavior on x { Soft { duration: Motion.softSwitch } }
    }
}
