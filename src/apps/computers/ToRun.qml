import QtQuick
import "../kit"
import "../../"
import "../../mobile"

// A line to type at the computer: what to do, the line, and what comes of it.
Column {
    id: root
    property string lead: ""
    property string command: ""
    property string after: ""
    property real size: 16
    spacing: Phone.theme.px(12)
    Line { width: parent.width; text: root.lead }
    Line { width: parent.width; mono: true; size: root.size; weight: 550; text: root.command; wrapMode: Text.Wrap }
    Note { width: parent.width; visible: text !== ""; text: root.after }
}
