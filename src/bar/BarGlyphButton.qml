import QtQuick
import "../"
import "../components/controls"

// A small icon button in a panel: 32 square, a faint tile under the pointer.
RimePressable {
    id: root
    property string icon: ""
    property var    art: null
    property string label: ""
    property color  color: Theme.textSecondary
    property real   iconSize: root.theme.px(17)
    implicitWidth: root.theme.px(32); implicitHeight: implicitWidth
    width: implicitWidth; height: implicitHeight
    radius: root.theme.px(9)
    pressedScale: Motion.reduced ? 1 : 0.86
    Accessible.name: root.label
    Rectangle {
        anchors.fill: parent; radius: root.radius
        color: Theme.surfaceHigh
        opacity: root.hovered || root.pressed ? 1 : 0
        Behavior on opacity { MotionFade { role: "hover" } }
    }
    BarIcon {
        anchors.centerIn: parent
        size: root.iconSize
        name: root.icon
        Binding on art { when: root.art !== null; value: root.art }
        color: root.hovered ? Theme.textPrimary : root.color
    }
    RimeFocusRing { target: root }
}
