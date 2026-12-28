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
    property string unit                // after the number, as large and quieter
    property string more
    property string glyph
    property bool none: false           // nothing was read
    property bool main: false           // the page's one coloured block
    readonly property bool flat: parent?.flat ?? false      // alone on a phone's page
    readonly property bool block: card.main && card.flat
    readonly property color second: card.block ? Look.blockSecond : Look.second
    default property alias body: under.data

    // Cards.qml says where, and how wide.
    onHeightChanged: parent?.settle()
    onVisibleChanged: parent?.settle()
    height: stack.height + 2 * stack.y
    radius: card.theme.px(card.flat ? 34 : 26); color: card.block ? Look.block : Look.group
    Accessible.role: Accessible.StaticText
    Accessible.name: [card.name, card.none ? "No readings" : card.value + (card.unit ? " " + card.unit : ""), card.more].filter(t => t !== "").join(", ")

    Column {
        id: stack
        x: card.theme.px(card.flat ? 22 : 20); y: card.theme.px(card.flat ? 20 : 18); width: parent.width - 2 * x
        spacing: card.theme.px(card.flat ? 1 : 4)
        // The coloured block's number says what it is: "9,000 steps".
        Row {
            visible: !card.block || card.none
            spacing: card.theme.px(8)
            Text { visible: card.glyph !== "" && !card.flat; anchors.verticalCenter: parent.verticalCenter; text: card.glyph; color: Look.second; font.family: Theme.fontIcon; font.pixelSize: card.theme.fs(18) }
            Words { text: card.name; color: card.second }
        }
        Row {
            visible: !card.none; width: parent.width
            spacing: card.theme.fs(card.flat ? 10 : 6)
            component Big: Words {
                size: card.flat ? 42 : 28
                font.letterSpacing: card.flat && !Phone.desk ? -0.02 * Phone.theme.fs(size) : 0
            }
            // A long one gets smaller before it is cut.
            Big {
                width: card.unit ? implicitWidth : parent.width; text: card.value; strong: true
                color: card.block ? Look.blockInk : Look.ink
                fontSizeMode: card.flat && !card.unit ? Text.HorizontalFit : Text.FixedSize; minimumPixelSize: card.theme.fs(22)
            }
            Big { visible: card.unit !== ""; text: card.unit; font.weight: Font.Medium; color: card.second }
        }
        Words { visible: card.none; topPadding: card.theme.px(card.flat ? 4 : 0); text: "No readings"; color: card.flat ? card.block ? Look.blockInk : Look.ink : Look.second; size: card.flat ? 17 : 16 }
        Words { width: parent.width; visible: text !== ""; text: card.more; color: card.second; wrapMode: Text.Wrap }
        Item { visible: card.flat && under.height > 0; width: 1; height: card.theme.px(14) }
        Item { id: under; width: parent.width; height: childrenRect.height }
    }
}
