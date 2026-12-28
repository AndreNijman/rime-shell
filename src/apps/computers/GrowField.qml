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
    radius: Phone.theme.px(PhoneLook.corner.control)
    color: PhoneLook.pageRaised
    Flickable {
        id: view
        anchors { fill: parent; topMargin: root.pad; bottomMargin: root.pad; leftMargin: Phone.theme.px(20); rightMargin: Phone.theme.px(20) }
        clip: true
        contentHeight: edit.contentHeight
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height
        Line {
            visible: edit.text === "" && edit.preeditText === ""
            x: Phone.theme.px(3); width: view.width - x         // clear of the cursor
            text: root.hint; quiet: true; elide: Text.ElideRight; wrapMode: Text.NoWrap
        }
        TextEdit {
            id: edit
            width: view.width; height: Math.max(contentHeight, view.height)
            textFormat: TextEdit.PlainText; wrapMode: TextEdit.Wrap
            color: PhoneLook.pageInk; selectionColor: PhoneLook.pageHigh; selectedTextColor: PhoneLook.pageInk
            font.family: PhoneLook.font; font.pixelSize: Phone.theme.fs(PhoneLook.text.row); font.weight: 550
            // Still: a blinking one draws twice a second.
            cursorDelegate: Rectangle { width: Phone.theme.px(2); color: PhoneLook.appAccent; visible: edit.activeFocus }
            Accessible.name: root.hint
            onCursorRectangleChanged: {
                const c = cursorRectangle
                if (c.y < view.contentY) view.contentY = c.y
                else if (c.y + c.height > view.contentY + view.height) view.contentY = c.y + c.height - view.height
            }
        }
    }
}
