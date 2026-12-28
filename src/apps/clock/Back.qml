import QtQuick
import "../../mobile"
import "../kit"

// The way back from a page that lies over another, on a phone.
Press {
    x: theme.px(12); y: theme.px(4); width: theme.px(52); height: width
    name: "Back"
    Symbol { anchors.centerIn: parent; glyph: "back"; size: 22; color: Look.ink }
}
