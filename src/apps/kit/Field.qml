import QtQuick
import "../../"
import "../../mobile"

// One line to type in.
Rectangle {
    id: root
    property alias text: input.text
    property string hint: ""
    property bool secret: false
    property alias input: input
    signal accepted()

    height: Phone.theme.px(54); radius: height / 2
    color: Theme.surfaceHigh
    border.width: input.activeFocus ? Phone.theme.px(2) : 0; border.color: Theme.active
    Line {
        anchors { left: input.left; right: input.right; verticalCenter: parent.verticalCenter }
        visible: input.text === "" && input.preeditText === ""
        text: root.hint; size: 16; quiet: true; elide: Text.ElideRight; wrapMode: Text.NoWrap
    }
    TextInput {
        id: input
        anchors { fill: parent; leftMargin: Phone.theme.px(20); rightMargin: Phone.theme.px(20) }
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        color: Theme.textPrimary; selectionColor: Theme.accentContainer; selectedTextColor: Theme.textOnAccentContainer
        font.family: Theme.fontUi; font.pixelSize: Phone.theme.fs(16)
        echoMode: root.secret ? TextInput.Password : TextInput.Normal
        inputMethodHints: root.secret ? Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText : Qt.ImhNone
        Accessible.name: root.hint
        onAccepted: root.accepted()
    }
}
