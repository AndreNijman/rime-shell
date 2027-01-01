import QtQuick
import "../"
import "../../"
import "../../components/controls"

// A button with a word on it. `tone`: "" plain, "go" the one to press, "bad"
// for what cannot be undone.
RimePressable {
    id: root
    property string text: ""
    property string label: root.text     // what a screen reader says
    property string tone: ""
    implicitWidth: words.implicitWidth + 2 * root.theme.px(11)
    implicitHeight: root.theme.px(28)
    width: implicitWidth; height: implicitHeight
    radius: Math.max(0, Math.round(root.theme.cornerRadius * 0.53))
    hitMargin: root.theme.px(2)
    pressedScale: Motion.reduced ? 1 : 0.955
    Accessible.name: root.label
    Rectangle {
        anchors.fill: parent; radius: root.radius
        color: root.tone === "bad" ? (root.hovered ? Theme.dangerFillHover : Theme.dangerFill)
             : root.tint(root.tone === "go" && root.interactive ? Theme.active : Theme.surfaceHigh)
        Behavior on color { MotionColor { role: "hover" } }
    }
    BarText {
        id: words
        anchors.centerIn: parent
        k: root.theme.scale; text: root.text
        font.pixelSize: root.theme.fs(12); font.weight: Font.DemiBold
        color: root.tone === "bad" ? Theme.fixedLight : root.tone === "go" && root.interactive ? Theme.onAccent : Theme.textPrimary
    }
    RimeFocusRing { target: root }
}
