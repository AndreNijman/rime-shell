import QtQuick
import "../../mobile"

// What an alarm or a timer is called, typed straight on the page.
Ruled {
    id: root
    property alias text: input.text
    signal done()
    TextInput {
        id: input
        anchors.fill: parent
        verticalAlignment: TextInput.AlignVCenter; clip: true
        maximumLength: 60
        color: Look.ink; selectionColor: Look.ink; selectedTextColor: Look.page
        font.family: Look.font; font.pixelSize: Phone.theme.fs(23); font.weight: Font.Medium
        Accessible.role: Accessible.EditableText; Accessible.name: "Name"
        onAccepted: root.done()
    }
    Words { anchors.verticalCenter: parent.verticalCenter; visible: input.text === "" && input.preeditText === ""; text: "Name"; size: 23; font.weight: Font.Medium; color: Qt.alpha(Look.second, 0.75) }
}
