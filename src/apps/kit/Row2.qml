import QtQuick
import "../../"
import "../../mobile"

// One row of a Group: an icon on its square, its name, what is true of it, and
// at the end a word, a count that wants something, and an arrow where it leads
// somewhere.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property string glyph: ""
    property string label: ""
    property string detail: ""
    property string end: ""
    property color tile: PhoneLook.iconGround
    property color ink: PhoneLook.appAccent
    property color labelInk: PhoneLook.pageInk
    property color detailInk: PhoneLook.pageSecond
    property real column: 34            // the icon sits in the middle of this: 52 beside apps' own icons
    property int badge: 0
    property bool dim: false
    property bool leads: true           // false: nothing happens on a tap
    signal tapped()

    height: Math.max(root.theme.px(60), words.implicitHeight + root.theme.px(20))
    Accessible.role: root.leads ? Accessible.Button : Accessible.StaticText
    Accessible.name: root.label + (root.detail !== "" ? ", " + root.detail : "") + (root.badge > 0 ? ", " + root.badge + " waiting for you" : "")
    Accessible.onPressAction: if (root.leads) root.tapped()

    RowGround { pressed: area.pressed && area.containsMouse; inset: root.theme.px(28 + root.column) }
    Rectangle {
        id: icon
        anchors { left: parent.left; leftMargin: root.theme.px(14 + (root.column - 34) / 2); verticalCenter: parent.verticalCenter }
        width: root.theme.px(34); height: width; radius: root.theme.px(11); color: root.tile
        opacity: root.dim ? 0.6 : 1
        Symbol { anchors.centerIn: parent; glyph: root.glyph; color: root.ink; weight: 2.2 }
    }
    Column {
        id: words
        anchors { left: parent.left; leftMargin: root.theme.px(28 + root.column); right: tail.left; rightMargin: root.theme.px(8); verticalCenter: parent.verticalCenter }
        Line { width: parent.width; text: root.label; color: root.labelInk; elide: Text.ElideRight; wrapMode: root.leads ? Text.NoWrap : Text.Wrap; opacity: root.dim ? 0.7 : 1 }
        Line { width: parent.width; visible: text !== ""; text: root.detail; size: 14; quiet: true; color: root.detailInk; elide: Text.ElideRight; wrapMode: Text.NoWrap }
    }
    Row {
        id: tail
        anchors { right: parent.right; rightMargin: root.theme.px(14); verticalCenter: parent.verticalCenter }
        spacing: root.theme.px(8)
        Line { visible: root.end !== ""; text: root.end; size: 15; quiet: true; anchors.verticalCenter: parent.verticalCenter }
        Rectangle {
            visible: root.badge > 0; anchors.verticalCenter: parent.verticalCenter
            width: Math.max(height, n.implicitWidth + root.theme.px(12)); height: root.theme.px(24); radius: height / 2; color: Theme.attention
            Line { id: n; anchors.centerIn: parent; text: root.badge; size: 13; strong: true; color: Theme.onStatus(Theme.attention) }
        }
        Chevron { visible: root.leads; anchors.verticalCenter: parent.verticalCenter }
    }
    MouseArea { id: area; anchors.fill: parent; enabled: root.leads; onClicked: root.tapped() }
}
