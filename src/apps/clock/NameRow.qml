import QtQuick
import "../../mobile"
import "../kit"

// What an alarm or a timer is called, typed straight on the page.
RuledRow {
    id: root
    property alias name: input.text
    width: parent ? parent.width : 0; under: true
    signal done()
    TextInput {
        id: input
        anchors.fill: parent
        verticalAlignment: TextInput.AlignVCenter; clip: true
        maximumLength: 60
        color: Look.ink; selectionColor: Look.ink; selectedTextColor: Look.page
        font.family: Look.font; font.pixelSize: Phone.theme.fs(23); font.weight: Font.Medium
        Accessible.role: Accessible.EditableText; Accessible.name: "Name"
        // Still: a blinking one would redraw the page for as long as the keyboard is up.
        cursorDelegate: Rectangle { width: Phone.theme.px(2); color: Look.ink; visible: input.activeFocus }
        onCursorVisibleChanged: if (cursorVisible) cursorVisible = false
        onAccepted: root.done()
    }
    Words { anchors.verticalCenter: parent.verticalCenter; visible: input.text === "" && input.preeditText === ""; text: "Name"; size: 23; font.weight: Font.Medium; quiet: true }
}
