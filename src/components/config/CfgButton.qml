import QtQuick
import "../../"
import "../controls"

// Action button. variant: "default" | "accent" | "danger".
//
// Built on RimePressable (UI/UX roadmap v3 Phase 3): it dips when pressed, by
// pointer or by Space/Return; its hover and press are a state layer over its
// own surface; its focus ring shows only for keyboard focus. Its colours are
// the palette's roles, not translucent whites, so it reads on either scheme.
//
// One action shape across the shell (UI/UX Phase 17, visual roadmap §18/§21):
// the high surface, radiusS, no border, the token height for a button — the
// same button the network panes, the Hotspot form and the Agents card use.
// It was the raised surface (.05, near-invisible on the light sheet without
// the outline) inside an outlineStrong border, 28 px. A border is kept for
// the danger variant only: borders mean an input, the focus ring, or a
// confirmation that destroys something.
RimePressable {
    id: root

    property string label:   ""
    property string icon:    ""
    property string variant: "default"
    property bool   enabled: true
    signal clicked()

    // The new look (SettingsLook). `art` is its icon; a button with an icon and
    // no label is square and takes its name from `hint`. `ghost` has no ground
    // until it is pointed at. `confirm` asks for a second press, with that
    // question on the button, and forgets the first one after a moment.
    property string art:     ""
    property string hint:    ""
    property bool   ghost:   false
    property bool   turning: false
    property string confirm: ""
    readonly property bool armed: SettingsLook.on && root._armed
    property bool _armed: false
    readonly property bool _square: SettingsLook.on && root.art !== "" && root.label === ""
    Timer { id: disarm; interval: 2600; onTriggered: root._armed = false }
    onVisibleChanged: if (!root.visible) root._armed = false

    implicitWidth:  root._square ? root.implicitHeight : rowc.implicitWidth + (SettingsLook.on ? theme.px(26) : 24)
    implicitHeight: theme.controlStandard
    width:  implicitWidth
    height: implicitHeight
    radius: SettingsLook.on ? theme.px(9) : theme.radiusS
    interactive: root.enabled

    readonly property color _ink: root.armed || root.variant === "accent" ? SettingsLook.accentInk
        : root.variant === "danger" ? Theme.danger
        : root.ghost && !root.hovered ? SettingsLook.dim : Theme.textPrimary
    readonly property color _accent: variant === "danger" ? Theme.danger : Theme.accentText

    // A button that only a mouse can press is not a button for everyone. Tab
    // reaches it, Space and Return press it, and a reader is told it is a
    // button and what it says. CfgButton names ITSELF because its words are its
    // own label — CfgRow only supplies a name to controls that have none.
    Accessible.name:  root.armed ? root.confirm : root.label !== "" ? root.label : root.hint

    function press() {
        if (!root.enabled) return
        if (SettingsLook.on && root.confirm !== "" && !root._armed) {
            root._armed = true
            disarm.restart()
            return
        }
        root._armed = false
        root.clicked()
    }
    onActivated: root.press()

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: {
            if (SettingsLook.on) {
                if (root.armed) return root.tint(Theme.danger)
                if (root.variant === "accent") return root.hovered ? SettingsLook.accentHover : SettingsLook.accent
                if (root.ghost && !root.hovered) return "transparent"
                return root.hovered ? SettingsLook.buttonHover : SettingsLook.button
            }
            if (root.variant === "default")
                return root.tint(Theme.surfaceHigh)
            var a = root._accent
            var k = root.pressed ? 0.34 : root.hovered ? 0.28 : 0.15
            return Qt.rgba(a.r, a.g, a.b, k)
        }
        border.width: root.variant === "danger" && !SettingsLook.on ? 1 : 0
        border.color: Qt.rgba(root._accent.r, root._accent.g, root._accent.b, 0.42)
        Behavior on color { MotionColor { role: "hover" } }
    }
    Row {
        id: rowc
        anchors.centerIn: parent
        spacing: SettingsLook.on ? theme.px(7) : 5
        LookIcon {
            visible: SettingsLook.on && root.art !== ""
            name: root.art
            size: theme.px(16)
            color: root._ink
            anchors.verticalCenter: parent.verticalCenter
            RotationAnimation on rotation {
                running: root.turning && root.visible && SettingsLook.on && Motion.ambient
                from: 0; to: 360; duration: Motion.spinPeriod; loops: Animation.Infinite
                onRunningChanged: if (!running && target) target.rotation = 0
            }
        }
        Text {
            visible: root.icon !== "" && !SettingsLook.on
            text:    root.icon
            font.pixelSize: theme.fs(12)
            anchors.verticalCenter: parent.verticalCenter
            color: root.variant === "default" ? Theme.textPrimary : root._accent
        }
        Text {
            visible: text !== ""
            text: root.armed ? root.confirm : root.label
            font.pixelSize: SettingsLook.on ? theme.fs(13) : theme.typeCaption
            font.weight:    SettingsLook.on ? Font.DemiBold : Font.Medium
            anchors.verticalCenter: parent.verticalCenter
            color: SettingsLook.on ? root._ink : root.variant === "default" ? Theme.textPrimary : root._accent
        }
    }
    RimeFocusRing { target: root }
}
