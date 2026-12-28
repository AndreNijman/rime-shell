import QtQuick
import QtQuick.Shapes
import "../../"
import "../../mobile"
import "../kit"

// The button the app is for: white for a photo, in the one colour for a film. A
// photo that takes a while fills the ring round it.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property bool film: false
    property bool going: false          // a film, or the count before a photo
    property real progress: -1
    signal tapped()
    width: root.theme.px(80); height: width
    opacity: root.enabled ? 1 : 0.4
    Accessible.role: Accessible.Button
    Accessible.name: root.film ? (root.going ? "Stop filming" : "Start filming") : root.going ? "Stop the timer" : "Take a photo"
    Accessible.onPressAction: root.tapped()

    Rectangle { anchors.fill: parent; radius: width / 2; color: "transparent"; border { width: root.theme.px(3); color: root.progress >= 0 ? PhoneLook.pageHigh : PhoneLook.pageInk } }
    Shape {
        anchors.fill: parent; visible: root.progress >= 0; preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: root.theme.px(3); strokeColor: PhoneLook.pageInk; fillColor: "transparent"; capStyle: ShapePath.RoundCap
            PathAngleArc { centerX: root.width / 2; centerY: root.height / 2; radiusX: (root.width - root.theme.px(3)) / 2; radiusY: radiusX; startAngle: -90; sweepAngle: 360 * Math.max(0.001, root.progress) }
        }
    }
    Rectangle {
        readonly property bool square: root.film && root.going
        anchors.centerIn: parent
        width: root.theme.px(square ? 30 : 64); height: width; radius: square ? root.theme.px(9) : width / 2
        color: root.film ? PhoneLook.block : PhoneLook.pageInk
        scale: area.pressed && !Motion.reduced ? 0.9 : 1
        Behavior on scale { Soft { duration: area.pressed ? Motion.softPress : Motion.softLift } }
        Behavior on width { enabled: !Motion.reduced; Soft { duration: Motion.softSwitch } }
        Behavior on radius { enabled: !Motion.reduced; Soft { duration: Motion.softSwitch } }
        Line { anchors.centerIn: parent; visible: !root.film && root.going; text: "Stop"; size: PhoneLook.text.small; weight: 600; color: PhoneLook.pageButtonInk }
    }
    MouseArea { id: area; anchors { fill: parent; margins: -root.theme.px(6) } onClicked: root.tapped() }
}
