import QtQuick
import "../"

// A switch with only its sign. Held, it says what it is.
TouchButton {
    id: root
    property bool on: false
    height: root.theme.px(52)
    radius: root.theme.px(18)
    fill: root.on ? Theme.active : Theme.surfaceHigh
    ink: root.on ? Theme.onAccent : Theme.textPrimary
    Accessible.role: Accessible.CheckBox
    Accessible.checked: root.on
    onHeld: MobileState.say(root.name + (root.on ? ": on" : ": off"))
}
