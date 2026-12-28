import QtQuick
import "../"

// A switch with only its sign: white is on. Held, Controls says what it is.
TouchButton {
    id: root
    property string sign: ""
    property bool on: false
    height: root.theme.px(66)
    fill: root.on ? PhoneLook.lit : PhoneLook.surface
    Accessible.role: Accessible.CheckBox
    Accessible.checked: root.on
    LineSign { anchors.centerIn: parent; width: root.theme.px(26); height: width; name: root.sign; ink: root.on ? PhoneLook.backdrop : PhoneLook.ink }
}
