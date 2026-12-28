import QtQuick
import "../../"
import "../../mobile"

// One line to type in.
Rectangle {
    id: root
    property alias text: input.text
    property string hint: ""
    property string glyph: ""
    property bool secret: false
    property alias input: input
    property real spare: 0              // kept free at the right, for a button put there
    signal accepted()

    height: Phone.theme.px(52); radius: height / 2
    color: PhoneLook.pageRaised
    Text { id: sign; visible: root.glyph !== ""; x: Phone.theme.px(18); anchors.verticalCenter: parent.verticalCenter; text: root.glyph; color: PhoneLook.pageSecond; font.family: Theme.fontIcon; font.pixelSize: Phone.theme.fs(21) }
    Line {
        anchors { left: input.left; right: input.right; verticalCenter: parent.verticalCenter }
        visible: input.text === "" && input.preeditText === ""
        text: root.hint; quiet: true; font.weight: Font.Medium; elide: Text.ElideRight; wrapMode: Text.NoWrap
    }
    TextInput {
        id: input
        anchors { fill: parent; leftMargin: sign.visible ? sign.x + sign.width + Phone.theme.px(11) : Phone.theme.px(20); rightMargin: Math.max(root.spare, Phone.theme.px(20)) }
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        color: PhoneLook.pageInk; selectionColor: PhoneLook.iconGround; selectedTextColor: PhoneLook.pageInk
        font.family: PhoneLook.font; font.pixelSize: Phone.theme.fs(16.5); font.weight: Font.Medium
        // Still: a blinking one draws twice a second.
        cursorDelegate: Rectangle { width: Phone.theme.px(2); color: PhoneLook.appAccent; visible: input.activeFocus }
        echoMode: root.secret ? TextInput.Password : TextInput.Normal
        inputMethodHints: root.secret ? Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText : Qt.ImhNone
        Accessible.name: root.hint
        onAccepted: root.accepted()
    }
}
