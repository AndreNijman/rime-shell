import QtQuick
import "../../"
import "../../mobile"
import "../clock"

// One subject: its name, the number that matters, and what is under it. A card beside others in a window; on a phone a
// part of the page, with a line under it.
Rectangle {
    id: card
    readonly property ThemeSet theme: Phone.theme
    property string name
    property string value
    property string more
    property string glyph
    property bool none: false           // nothing was read
    property bool last: false
    readonly property bool flat: parent?.flat ?? false
    default property alias body: under.data

    // Cards.qml says where, and how wide.
    onHeightChanged: parent?.settle()
    onVisibleChanged: parent?.settle()
    height: stack.height + 2 * stack.y
    radius: card.flat ? 0 : card.theme.px(PhoneLook.corner.group); color: card.flat ? "transparent" : Look.group
    Accessible.role: Accessible.StaticText
    Accessible.name: [card.name, card.none ? "No readings" : card.value, card.more].filter(t => t !== "").join(", ")

    Column {
        id: stack
        x: card.flat ? 0 : card.theme.px(20); y: card.theme.px(card.flat ? 24 : 18); width: parent.width - 2 * x
        spacing: card.theme.px(4)
        Row {
            spacing: card.theme.px(8)
            Text { visible: card.glyph !== "" && !card.flat; anchors.verticalCenter: parent.verticalCenter; text: card.glyph; color: Look.second; font.family: Theme.fontIcon; font.pixelSize: card.theme.fs(18) }
            Words { text: card.name; quiet: !card.flat; size: card.flat ? PhoneLook.text.strong : PhoneLook.text.plain; font.weight: card.flat ? Font.Bold : Font.Normal }
        }
        // A long one gets smaller before it is cut.
        Words {
            visible: !card.none; width: parent.width; text: card.value; size: card.flat ? 36 : 28; strong: true
            font.family: card.flat ? Look.title : Look.font; font.letterSpacing: card.flat && !Phone.desk ? -0.02 * font.pixelSize : 0
            fontSizeMode: card.flat ? Text.HorizontalFit : Text.FixedSize; minimumPixelSize: card.theme.fs(22)
        }
        Words { visible: card.none; text: "No readings"; quiet: true; size: PhoneLook.text.entry }
        Words { width: parent.width; visible: text !== ""; text: card.more; quiet: true; wrapMode: Text.Wrap }
        Item { visible: card.flat && under.height > 0; width: 1; height: card.theme.px(6) }
        Item { id: under; width: parent.width; height: childrenRect.height }
    }
    Rectangle { visible: card.flat && !card.last; anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Look.divider }
}
