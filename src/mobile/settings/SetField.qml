import QtQuick
import "../"
import "../../"

// One line to type in.
Rectangle {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property alias text: input.text
    property alias hints: input.inputMethodHints
    property string placeholder: ""
    property bool secret: false
    property bool round: false
    signal accepted()
    function take() { input.forceActiveFocus() }

    height: root.theme.px(52)
    radius: root.round ? height / 2 : root.theme.px(16)
    color: root.round ? Theme.surfaceRaised : Theme.surfaceHigh
    border.width: input.activeFocus ? root.theme.px(2) : 0; border.color: Theme.active

    Text {
        anchors { left: input.left; right: input.right; verticalCenter: parent.verticalCenter }
        visible: input.text === "" && input.preeditText === ""
        text: root.placeholder; color: Theme.textSecondary; elide: Text.ElideRight
        font: input.font
    }
    TextInput {
        id: input
        anchors { fill: parent; leftMargin: root.theme.px(18); rightMargin: root.theme.px(18) }
        verticalAlignment: TextInput.AlignVCenter; clip: true
        echoMode: root.secret ? TextInput.Password : TextInput.Normal
        inputMethodHints: root.secret ? Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase : Qt.ImhNone
        color: Theme.textPrimary; selectionColor: Theme.active; selectedTextColor: Theme.onAccent
        font.family: PhoneLook.font; font.pixelSize: root.theme.fs(16)
        Accessible.role: Accessible.EditableText
        Accessible.name: root.placeholder
        Accessible.passwordEdit: root.secret
        onAccepted: root.accepted()
    }
}
