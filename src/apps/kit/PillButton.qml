import QtQuick
import "../../"
import "../../mobile"

// A button with words on it. `strong` is the one thing the page is for, and a
// page has one. `plain` is for everything else: only its words, in the accent,
// with room for a finger around them. It gives under the finger and acts on
// release.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property string label: ""
    property string glyph: ""
    property string name: root.label          // what a screen reader says
    property bool strong: false
    property bool danger: false
    property bool plain: false
    property color fill: root.plain ? "transparent" : root.strong && root.enabled ? PhoneLook.pageButton : PhoneLook.pageHigh
    property color ink: root.plain || root.danger ? PhoneLook.appAccent : root.strong && root.enabled ? PhoneLook.pageButtonInk : PhoneLook.pageInk
    readonly property bool pressed: area.pressed && area.containsMouse
    signal tapped()

    implicitWidth: root.plain ? row.implicitWidth : Math.max(root.theme.px(64), row.implicitWidth + root.theme.px(44))
    height: root.theme.px(root.plain ? 48 : 54)
    opacity: root.enabled ? 1 : 0.5
    Accessible.role: Accessible.Button
    Accessible.name: root.name
    Accessible.onPressAction: root.tapped()

    scale: root.pressed && !Motion.reduced ? 0.96 : 1
    Behavior on scale { NumberAnimation { duration: root.pressed ? Motion.pressIn : Motion.pressOut } }

    Rectangle {
        visible: !root.plain
        anchors.fill: parent; radius: root.theme.px(PhoneLook.corner.control); color: root.fill
        Rectangle { anchors.fill: parent; radius: parent.radius; color: root.ink; opacity: root.pressed ? 0.1 : 0 }
    }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: root.theme.px(9)
        opacity: root.plain && root.pressed ? 0.6 : 1
        Symbol { visible: root.glyph !== ""; anchors.verticalCenter: parent.verticalCenter; glyph: root.glyph; color: root.ink }
        Line { visible: root.label !== ""; anchors.verticalCenter: parent.verticalCenter; text: root.label; color: root.ink; size: root.plain ? PhoneLook.text.entry : PhoneLook.text.row; weight: 700; wrapMode: Text.NoWrap }
    }
    MouseArea { id: area; x: root.plain ? -root.theme.px(12) : 0; width: parent.width - 2 * x; height: parent.height; onClicked: root.tapped() }
}
