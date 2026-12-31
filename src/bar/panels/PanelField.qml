import QtQuick
import "../"
import "../../"
import "../../components/controls"
import "art.js" as Art

// One line to type in. `secret` hides what is typed until the eye is pressed.
Item {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    property string label: ""            // the words in it while it is empty, and its name
    property string hint: root.label
    property string spoken: root.label   // what a screen reader says: for a password, which one
    property string icon: ""             // a small one in front ("search")
    property bool   secret: false
    property alias  text: input.text
    property alias  maximumLength: input.maximumLength
    property alias  inputMethodHints: input.inputMethodHints
    readonly property alias input: input
    property bool   _plain: false
    signal edited(string text)
    signal accepted()

    function focusIt() { input.forceActiveFocus(Qt.OtherFocusReason) }
    function forget() { input.text = ""; root._plain = false }

    implicitHeight: root.theme.px(32)
    height: implicitHeight

    Rectangle {
        anchors.fill: parent; radius: root.theme.px(9)
        color: Theme.surfaceOverlay
        border.width: input.activeFocus ? 2 : 1
        border.color: input.activeFocus ? Theme.accentText : over.hovered ? Theme.outlineStrong : Theme.outlineSoft
        Behavior on border.color { MotionColor { role: "state" } }
    }
    HoverHandler { id: over; cursorShape: Qt.IBeamCursor }
    BarIcon {
        visible: root.icon !== ""
        x: root.theme.px(9); anchors.verticalCenter: parent.verticalCenter
        size: root.theme.px(16); name: root.icon; color: Theme.textSecondary
    }
    BarText {
        anchors.fill: input
        k: root.theme.scale; text: root.hint
        font.weight: Font.Normal; color: Theme.textTertiary; elide: Text.ElideRight
        visible: input.text === "" && input.preeditText === ""
    }
    TextInput {
        id: input
        objectName: "field:" + root.label
        anchors { fill: parent; leftMargin: root.theme.px(root.icon !== "" ? 32 : 10); rightMargin: root.secret ? root.theme.px(34) : root.theme.px(10) }
        verticalAlignment: TextInput.AlignVCenter
        activeFocusOnTab: true
        clip: true
        selectByMouse: true
        color: Theme.textPrimary
        font.family: Theme.fontUi; font.pixelSize: root.theme.fs(13)
        selectionColor: Qt.alpha(Theme.active, 0.35)
        echoMode: root.secret && !root._plain ? TextInput.Password : TextInput.Normal
        inputMethodHints: root.secret ? Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase : Qt.ImhNone
        Accessible.role: Accessible.EditableText
        Accessible.name: root.spoken
        Accessible.description: root.secret ? root.spoken : ""      // Qt gives a password field no name
        onTextEdited: root.edited(input.text)
        onAccepted: root.accepted()
    }
    BarGlyphButton {
        visible: root.secret
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        focusOnPress: false
        art: root._plain ? Art.ART.hide : Art.ART.show
        label: root._plain ? "Hide password" : "Show password"
        onActivated: root._plain = !root._plain
    }
}
