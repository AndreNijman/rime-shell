import QtQuick
import "../../"

// The ring round the picture that is in use. It fades in and closes up on it.
Rectangle {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    required property Item target
    property bool on: false

    anchors.fill: target
    anchors.margins: -theme.px(4)
    radius: target.radius + theme.px(4)
    color: "transparent"
    border.width: 2
    border.color: SettingsLook.accent
    visible: SettingsLook.on && opacity > 0
    opacity: root.on ? 1 : 0
    scale: root.on || Motion.reduced ? 1 : 1.03
    Behavior on opacity { MotionFade {} }
    Behavior on scale { MotionMove { role: "page" } }
}
