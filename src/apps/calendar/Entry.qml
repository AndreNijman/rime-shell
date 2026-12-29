import QtQuick
import "../kit"
import "../../"
import "../../mobile"

// Words typed straight onto the page. One paragraph, or `many`.
Item {
    id: root
    property alias text: input.text
    property string hint: ""
    property string name: root.hint
    property int size: 19
    property int weight: 500
    property bool many: false
    property alias input: input
    signal accepted()
    implicitHeight: Math.max(Phone.theme.px(48), input.implicitHeight)
    Line {
        width: parent.width; anchors.verticalCenter: root.many ? undefined : parent.verticalCenter; y: input.y
        visible: input.text === "" && input.preeditText === ""
        text: root.hint; size: root.size; weight: root.weight; color: PhoneLook.pageSecond; font.letterSpacing: input.font.letterSpacing; wrapMode: Text.NoWrap; elide: Text.ElideRight
    }
    TextEdit {
        id: input
        width: parent.width; anchors.verticalCenter: parent.verticalCenter
        wrapMode: TextEdit.Wrap; textFormat: TextEdit.PlainText
        color: PhoneLook.pageInk; selectionColor: PhoneLook.pageHigh; selectedTextColor: PhoneLook.pageInk
        font.family: PhoneLook.font; font.pixelSize: Phone.theme.fs(root.size); font.weight: root.weight; font.letterSpacing: root.size >= PhoneLook.text.heading ? -0.02 * Phone.theme.fs(root.size) : 0
        // Still, and Qt's own turned off: that one draws twice a second, seen or not.
        onCursorVisibleChanged: if (cursorVisible) cursorVisible = false
        cursorDelegate: Rectangle { width: Phone.theme.px(2); color: PhoneLook.pageInk; visible: input.activeFocus }
        Keys.onPressed: e => { if (!root.many && (e.key === Qt.Key_Return || e.key === Qt.Key_Enter)) { e.accepted = true; root.accepted() } }
        Accessible.role: Accessible.EditableText; Accessible.name: root.name
    }
    // The room around the words is theirs too.
    MouseArea { anchors.fill: parent; z: -1; onClicked: { input.forceActiveFocus(); input.cursorPosition = input.length } }
}
