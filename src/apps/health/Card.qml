import QtQuick
import "../../"
import "../../mobile"
import "../clock"

// One subject: its name, the number that matters, and what is under it.
Rectangle {
    id: card
    readonly property ThemeSet theme: Phone.theme
    property string name
    property string value
    property string more
    property string glyph
    default property alias body: under.data

    // Cards.qml says where, and how wide.
    onHeightChanged: parent?.settle()
    onVisibleChanged: parent?.settle()
    height: stack.height + 2 * card.theme.px(18)
    radius: card.theme.px(26); color: Theme.surfaceRaised
    Accessible.role: Accessible.StaticText
    Accessible.name: [card.name, card.value, card.more].filter(t => t !== "").join(", ")

    Column {
        id: stack
        x: card.theme.px(20); y: card.theme.px(18); width: parent.width - 2 * x
        spacing: card.theme.px(4)
        Row {
            spacing: card.theme.px(8)
            Text { visible: card.glyph !== ""; anchors.verticalCenter: parent.verticalCenter; text: card.glyph; color: Theme.textSecondary; font.family: Theme.fontIcon; font.pixelSize: card.theme.fs(18) }
            Words { text: card.name; quiet: true }
        }
        Words { width: parent.width; text: card.value; size: 28; strong: true }
        Words { width: parent.width; visible: text !== ""; text: card.more; quiet: true; wrapMode: Text.Wrap }
        Item { id: under; width: parent.width; height: childrenRect.height }
    }
}
