import QtQuick
import "../../"
import "../../mobile"

// A button with words on it. `strong` is the one thing the page is for,
// `small` sits at the end of a row, `plain` is only its words. It gives under
// the finger and acts on release.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property string label: ""
    property string glyph: ""
    property string name: root.label          // what a screen reader says
    property bool strong: false
    property bool danger: false
    property bool small: false
    property bool plain: false
    property color fill: root.plain ? "transparent" : root.strong && root.enabled ? PhoneLook.appAccent : PhoneLook.pageRaised
    property color ink: root.danger ? Theme.danger : root.strong && root.enabled ? PhoneLook.appAccentInk : root.plain ? PhoneLook.appAccent : PhoneLook.pageInk
    readonly property bool pressed: area.pressed && area.containsMouse
    signal tapped()

    implicitWidth: Math.max(root.theme.px(64), row.implicitWidth + (root.plain ? root.theme.px(20) : root.theme.px(root.small ? 34 : 44)))
    height: root.small ? root.theme.px(40) : root.plain ? Phone.touch : root.theme.px(52)
    opacity: root.enabled ? 1 : 0.5
    Accessible.role: Accessible.Button
    Accessible.name: root.name
    Accessible.onPressAction: root.tapped()

    scale: root.pressed && !Motion.reduced ? 0.94 : 1
    Behavior on scale { NumberAnimation { duration: root.pressed ? Motion.pressIn : Motion.pressOut } }

    Rectangle {
        anchors.fill: parent; radius: height / 2; color: root.fill
        Rectangle { anchors.fill: parent; radius: parent.radius; color: root.ink; opacity: root.pressed ? 0.1 : 0 }
    }
    Row {
        id: row
        x: root.plain ? root.theme.px(10) : Math.round((parent.width - width) / 2)
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.theme.px(9)
        Text { visible: root.glyph !== ""; anchors.verticalCenter: parent.verticalCenter; text: root.glyph; color: root.ink; font.family: Theme.fontIcon; font.pixelSize: root.theme.fs(21) }
        Line { visible: root.label !== ""; anchors.verticalCenter: parent.verticalCenter; text: root.label; color: root.ink; size: root.small ? 15 : 16.5; strong: true; wrapMode: Text.NoWrap }
    }
    MouseArea { id: area; anchors { fill: parent; margins: root.small ? -root.theme.px(6) : 0 } onClicked: root.tapped() }
}
