import QtQuick
import "../../"
import "../../mobile"

// One thing in a list: an icon in a tile, its name, what is true of it, and a
// mark at the end when it wants something.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property string glyph: ""
    property string label: ""
    property string detail: ""
    property string end: ""
    property color tile: Theme.surfaceHigh
    property color ink: Theme.textPrimary
    property color detailInk: Theme.textSecondary
    property int badge: 0
    property bool dim: false
    signal tapped()

    height: root.theme.px(72)
    Accessible.role: Accessible.Button
    Accessible.name: root.label + (root.detail !== "" ? ", " + root.detail : "") + (root.badge > 0 ? ", " + root.badge + " waiting for you" : "")
    Accessible.onPressAction: root.tapped()

    scale: area.pressed && area.containsMouse ? Motion.pressScale : 1
    Behavior on scale { NumberAnimation { duration: Motion.pressIn } }

    Rectangle { anchors.fill: parent; radius: root.theme.px(22); color: Theme.textPrimary; opacity: area.pressed && area.containsMouse ? 0.08 : 0 }
    Rectangle {
        id: icon
        anchors { left: parent.left; leftMargin: root.theme.px(8); verticalCenter: parent.verticalCenter }
        width: root.theme.px(48); height: width; radius: root.theme.px(16); color: root.tile
        opacity: root.dim ? 0.6 : 1
        Text { anchors.centerIn: parent; text: root.glyph; color: root.ink; font.family: Theme.fontIcon; font.pixelSize: root.theme.fs(24) }
    }
    Column {
        anchors { left: icon.right; leftMargin: root.theme.px(14); right: tail.left; rightMargin: root.theme.px(8); verticalCenter: parent.verticalCenter }
        spacing: root.theme.px(2)
        Line { width: parent.width; text: root.label; size: 17; strong: true; elide: Text.ElideRight; wrapMode: Text.NoWrap; opacity: root.dim ? 0.7 : 1 }
        Line { width: parent.width; visible: text !== ""; text: root.detail; size: 14; color: root.detailInk; elide: Text.ElideRight; wrapMode: Text.NoWrap }
    }
    Row {
        id: tail
        anchors { right: parent.right; rightMargin: root.theme.px(12); verticalCenter: parent.verticalCenter }
        spacing: root.theme.px(8)
        Line { visible: root.end !== ""; text: root.end; size: 13; quiet: true; anchors.verticalCenter: parent.verticalCenter }
        Rectangle {
            visible: root.badge > 0
            width: Math.max(height, n.implicitWidth + root.theme.px(12)); height: root.theme.px(24); radius: height / 2; color: Theme.attention
            Line { id: n; anchors.centerIn: parent; text: root.badge; size: 13; strong: true; mono: true; color: Theme.onStatus(Theme.attention) }
        }
    }
    MouseArea { id: area; anchors.fill: parent; onClicked: root.tapped() }
}
