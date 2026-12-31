import QtQuick
import "../../"
import "../controls"

// A toggle. Bind `checked`; handle `toggled(value)` to persist.
//
// Built on RimePressable (UI/UX roadmap v3 Phase 16; brief §E "Toggle"):
// the track is the palette's high surface off and the accent on; the thumb
// travels on the selection beat (emphasizedDecel) and squeezes to .94 while
// pressed, instead of the whole switch dipping; the ring is for keyboard focus
// only.
RimePressable {
    id: root
    property bool checked: false
    signal toggled(bool value)

    implicitWidth:  SettingsLook.on ? theme.px(43) : 36
    implicitHeight: SettingsLook.on ? theme.px(32) : 20
    width:  implicitWidth
    height: implicitHeight
    radius: height / 2
    pressedScale: 1        // the thumb answers the press, not the whole switch

    // A switch carries no words of its own — they are in the CfgRow beside it,
    // which supplies the name. What the switch must say for itself is that it
    // is a checkbox and which way it is set: checkable without checked would
    // announce every toggle in the shell as "off".
    Accessible.role:      Accessible.CheckBox
    Accessible.checkable: true
    Accessible.checked:   root.checked
    Accessible.onToggleAction: if (!LockState.sealed) root.toggle()

    function toggle() { root.toggled(!root.checked) }
    onActivated: root.toggle()

    Rectangle {
        id: track
        anchors.fill: SettingsLook.on ? undefined : parent
        anchors.right:          SettingsLook.on ? parent.right : undefined
        anchors.verticalCenter: SettingsLook.on ? parent.verticalCenter : undefined
        width:        SettingsLook.on ? theme.px(40) : parent.width
        height:       SettingsLook.on ? theme.px(24) : parent.height
        radius:       height / 2
        color:        root.checked ? Theme.active : root.tint(SettingsLook.on ? SettingsLook.track : Theme.surfaceHigh)
        Behavior on color { MotionColor { role: "state" } }
    }
    Rectangle {
        id: knob
        readonly property real inset: SettingsLook.on ? theme.px(3) : 2
        parent: track
        width:  parent.height - 2 * inset
        height: width
        radius: height / 2
        y:      inset
        // The knob travels on a spring (a whisper of settle, kept velocity when
        // flipped back mid-travel; SpringFollower is exact at any refresh rate).
        x:      knobX.value
        SpringFollower { id: knobX; role: "toggle"
                         target: root.checked ? knob.parent.width - knob.width - knob.inset : knob.inset }
        scale:  root.pressed ? 0.94 : 1
        color:  root.checked ? (SettingsLook.on ? SettingsLook.accentInk : Theme.onAccent) : Theme.textSecondary
        Behavior on scale { MotionMove { role: "pressIn" } }
        Behavior on color { MotionColor { role: "state" } }
    }
    RimeFocusRing { target: root }
}
