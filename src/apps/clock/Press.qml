import QtQuick
import "../../mobile"

// A button of these apps: the page's main one, filled, or a second one beside it, which on a phone is an outline.
TouchButton {
    id: root
    property bool main: false
    property color line: Look.outline
    height: theme.px(Phone.desk ? 52 : 60)
    fill: main ? Look.main : Phone.desk ? Look.raised : "transparent"; ink: main ? Look.mainInk : Look.ink
    Rectangle { visible: !Phone.desk && !root.main; anchors.fill: parent; radius: height / 2; color: "transparent"; border { width: Math.max(1, root.theme.px(1)); color: root.line } }
}
