import QtQuick
import "../../"
import "../../mobile"

Rectangle {
    id: root
    property alias text: input.text
    signal done()
    height: Phone.theme.px(56); radius: Phone.theme.px(20); color: Look.raised
    TextInput {
        id: input
        activeFocusOnTab: Phone.desk
        anchors { fill: parent; leftMargin: Phone.theme.px(18); rightMargin: Phone.theme.px(18) }
        verticalAlignment: TextInput.AlignVCenter; clip: true
        maximumLength: 60
        color: Look.ink; selectionColor: Look.accent; selectedTextColor: Look.accentInk
        font.family: Look.font; font.pixelSize: Phone.theme.fs(16)
        Accessible.role: Accessible.EditableText; Accessible.name: "Name"
        onAccepted: root.done()
    }
    Words { anchors { left: parent.left; leftMargin: Phone.theme.px(18); verticalCenter: parent.verticalCenter }
            visible: input.text === "" && input.preeditText === ""; text: "Name"; size: 16; quiet: true }
}
