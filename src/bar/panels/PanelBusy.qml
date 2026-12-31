import QtQuick
import "../"
import "../../"

// Something is on its way. It turns only while it can be seen, and stands still
// with reduced motion.
Item {
    id: root
    property bool  running: false
    property color color: Theme.textSecondary
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    implicitWidth: root.theme.px(18); implicitHeight: implicitWidth
    width: implicitWidth; height: implicitHeight
    visible: root.running
    BarIcon { id: turn; anchors.fill: parent; name: "reboot"; size: parent.width; color: root.color }
    RotationAnimator {
        target: turn; from: 0; to: 360; duration: Motion.spinPeriod
        loops: Animation.Infinite; running: root.running && root.visible && Motion.loops
    }
}
