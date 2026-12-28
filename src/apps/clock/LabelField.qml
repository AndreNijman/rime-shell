import QtQuick
import "../../"
import "../../mobile"

Rectangle {
    id: root
    property alias text: input.text
    signal done()
    readonly property int words: Phone.desk ? 16 : 17
    readonly property real side: Phone.theme.px(Phone.desk ? 18 : 24)
    height: Phone.theme.px(Phone.desk ? 56 : 60); radius: Phone.desk ? Phone.theme.px(20) : height / 2; color: Look.field
    TextInput {
        id: input
        activeFocusOnTab: Phone.desk
        anchors { fill: parent; leftMargin: root.side; rightMargin: root.side }
        verticalAlignment: TextInput.AlignVCenter; clip: true
        maximumLength: 60
        color: Look.ink; selectionColor: Look.accent; selectedTextColor: Phone.desk ? Theme.onAccent : Look.page
        font.family: Look.font; font.pixelSize: Phone.theme.fs(root.words)
        Accessible.role: Accessible.EditableText; Accessible.name: "Name"
        onAccepted: root.done()
    }
    Words { anchors { left: parent.left; leftMargin: root.side; verticalCenter: parent.verticalCenter }
            visible: input.text === "" && input.preeditText === ""; text: "Name"; size: root.words; quiet: true }
}
