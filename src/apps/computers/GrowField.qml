import QtQuick
import "../kit"
import "../../"
import "../../mobile"

// Somewhere to write a few lines: it grows to five, then scrolls. Enter makes
// a line; sending is a button.
Rectangle {
    id: root
    property alias text: edit.text
    property alias input: edit
    property string hint: ""
    readonly property int pad: Phone.theme.px(15)

    height: Math.min(Math.max(edit.contentHeight, 0) + 2 * root.pad, Phone.theme.px(150))
    radius: Phone.theme.px(27)
    color: Theme.surfaceHigh
    border.width: edit.activeFocus ? Phone.theme.px(2) : 0; border.color: Theme.active
    Flickable {
        id: view
        anchors { fill: parent; topMargin: root.pad; bottomMargin: root.pad; leftMargin: Phone.theme.px(20); rightMargin: Phone.theme.px(20) }
        clip: true
        contentHeight: edit.contentHeight
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height
        Line {
            visible: edit.text === "" && edit.preeditText === ""
            width: view.width; text: root.hint; size: 16; quiet: true; elide: Text.ElideRight; wrapMode: Text.NoWrap
        }
        TextEdit {
            id: edit
            width: view.width; height: Math.max(contentHeight, view.height)
            textFormat: TextEdit.PlainText; wrapMode: TextEdit.Wrap
            color: Theme.textPrimary; selectionColor: Theme.accentContainer; selectedTextColor: Theme.textOnAccentContainer
            font.family: Theme.fontUi; font.pixelSize: Phone.theme.fs(16)
            Accessible.name: root.hint
            onCursorRectangleChanged: {
                const c = cursorRectangle
                if (c.y < view.contentY) view.contentY = c.y
                else if (c.y + c.height > view.contentY + view.height) view.contentY = c.y + c.height - view.height
            }
        }
    }
}
