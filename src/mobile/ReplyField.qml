import QtQuick
import "../"

// An answer to a notification, written in its card.
Rectangle {
    id: root
    required property var note
    readonly property ThemeSet theme: Phone.theme
    height: Phone.touch; radius: height / 2
    color: PhoneLook.panel.off

    // The keyboard goes only when the focus leaves while the field still lives.
    Item { id: rest }
    Component.onCompleted: { field.text = MobileNotes.draftFor(root.note); field.forceActiveFocus() }
    function leave() { rest.forceActiveFocus(); OskService.hide() }
    function send() {
        if (field.text.trim() === "") return
        const n = root.note, t = field.text
        field.text = ""
        root.leave()
        MobileNotes.reply(n, t)
    }
    Connections {
        target: OskService
        // The keyboard put away with nothing written: not a reply after all.
        function onOpenChanged() { if (!OskService.open && field.text === "") { rest.forceActiveFocus(); MobileNotes.replyTo = null } }
    }

    TextInput {
        id: field
        anchors { left: parent.left; leftMargin: root.theme.px(18); right: go.left; rightMargin: root.theme.px(4); top: parent.top; bottom: parent.bottom }
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        color: PhoneLook.panel.ink; selectionColor: PhoneLook.panel.on; selectedTextColor: PhoneLook.panel.inkOn
        font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.entry)
        Accessible.role: Accessible.EditableText
        Accessible.name: hint.text
        onTextEdited: MobileNotes.keep(root.note, text)
        onAccepted: root.send()
        Keys.onEscapePressed: { text = ""; MobileNotes.keep(root.note, ""); root.leave(); MobileNotes.replyTo = null }
        cursorDelegate: Rectangle { width: root.theme.px(2); color: PhoneLook.panel.on; visible: field.activeFocus && OskService.open }
        Text {
            id: hint
            visible: field.text === "" && field.preeditText === ""
            anchors { fill: parent; leftMargin: root.theme.px(4) } verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight; textFormat: Text.PlainText
            text: root.note && root.note.inlineReplyPlaceholder || "Reply"; color: PhoneLook.panel.second; font: field.font
        }
    }
    TouchButton {
        id: go
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        enabled: field.text.trim() !== ""
        glyph: "󰒊"; name: "Send"; ink: PhoneLook.panel.on
        onTapped: root.send()
    }
}
