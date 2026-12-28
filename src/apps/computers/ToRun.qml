import QtQuick
import "../kit"
import "../../"
import "../../mobile"

// A line to type at the computer: what to do, the line, and what comes of it.
Card {
    id: root
    property string lead: ""
    property string command: ""
    property string after: ""
    spacing: Phone.theme.px(PhoneLook.gap)
    Line { width: parent.width; text: root.lead }
    Line { width: parent.width; mono: true; size: PhoneLook.text.small; text: root.command; wrapMode: Text.Wrap }
    Note { width: parent.width; visible: text !== ""; text: root.after }
}
