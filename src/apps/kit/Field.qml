import QtQuick
import "../../"
import "../../mobile"

// One line to type in. `search` is the page's own search field: the brightest
// thing on it, with its symbol where the thumb is and, once something is
// typed, the way to be rid of it there.
Rectangle {
    id: root
    property alias text: input.text
    property string hint: ""
    property string glyph: ""
    property bool search: false
    property bool secret: false
    property alias input: input
    property real spare: 0              // kept free at the right, for a button put there
    signal accepted()
    readonly property color ink: root.search && PhoneLook.dark ? PhoneLook.pageButtonInk : PhoneLook.pageInk
    readonly property color faint: root.search && PhoneLook.dark ? Qt.alpha(root.ink, 0.66) : PhoneLook.pageSecond

    height: Phone.theme.px(60); radius: height / 2
    color: root.search && PhoneLook.dark ? PhoneLook.pageButton : PhoneLook.pageRaised
    Symbol { id: sign; visible: root.glyph !== "" && !root.search; x: Phone.theme.px(PhoneLook.pad); anchors.verticalCenter: parent.verticalCenter; glyph: root.glyph; color: root.faint }
    Line {
        // Clear of the cursor.
        anchors { left: input.left; leftMargin: Phone.theme.px(3); right: input.right; verticalCenter: parent.verticalCenter }
        visible: input.text === "" && input.preeditText === ""
        text: root.hint; color: root.faint; elide: Text.ElideRight; wrapMode: Text.NoWrap
    }
    TextInput {
        id: input
        anchors { fill: parent; leftMargin: sign.visible ? sign.x + sign.width + Phone.theme.px(PhoneLook.gap) : Phone.theme.px(PhoneLook.corner.card - PhoneLook.gap)
                  rightMargin: Math.max(root.spare, root.search ? root.height : Phone.theme.px(PhoneLook.pad)) }
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        color: root.ink; selectionColor: Qt.alpha(root.ink, 0.22); selectedTextColor: root.ink
        font.family: PhoneLook.font; font.pixelSize: Phone.theme.fs(PhoneLook.text.row); font.weight: 500
        // Still: a blinking one draws twice a second.
        cursorDelegate: Rectangle { width: Phone.theme.px(2); color: root.ink; visible: input.activeFocus }
        echoMode: root.secret ? TextInput.Password : TextInput.Normal
        inputMethodHints: root.secret ? Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText : Qt.ImhNone
        Accessible.name: root.hint
        onAccepted: root.accepted()
    }
    Symbol { visible: root.search && root.text === ""; anchors { right: parent.right; rightMargin: (root.height - width) / 2; verticalCenter: parent.verticalCenter } glyph: "search"; color: root.ink }
    PillButton {
        visible: root.search && root.text !== ""
        readonly property int around: Phone.theme.px(PhoneLook.tight)
        anchors { right: parent.right; rightMargin: around; verticalCenter: parent.verticalCenter }
        width: height; height: root.height - 2 * around
        glyph: "x"; name: "Clear"; fill: root.ink; ink: root.color
        onTapped: root.text = ""
    }
}
