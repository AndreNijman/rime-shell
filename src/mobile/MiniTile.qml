import QtQuick
import "../"

// A switch with only its sign: white is on. Held, it says what it is.
TouchButton {
    id: root
    property string sign: ""
    property bool on: false
    height: root.theme.px(66)
    fill: root.on ? PhoneLook.lit : PhoneLook.surface
    Accessible.role: Accessible.CheckBox
    Accessible.checked: root.on
    onHeld: MobileState.say(root.name + (root.on ? " is on" : " is off"))
    LineSign { anchors.centerIn: parent; width: root.theme.px(26); height: width; name: root.sign; ink: root.on ? PhoneLook.backdrop : PhoneLook.ink }
}
