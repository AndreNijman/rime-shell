import QtQuick
import "../../mobile"

// A time to read from across a room, what is before the first colon in the colour of words and the rest in the accent:
// Rime's tall digits on a phone, plain ones in a window on a desktop.
Item {
    id: root
    property string text
    property int size: 132              // how tall the digits are
    property bool quiet: false
    readonly property int split: root.text.indexOf(":") + 1
    readonly property color ink: root.quiet ? Look.second : Look.ink
    readonly property color after: root.quiet ? Look.second : Look.accentText
    implicitWidth: Phone.desk ? plain.width : tall.width; implicitHeight: Phone.desk ? plain.height : tall.height
    TallDigits {
        id: tall
        visible: !Phone.desk
        text: root.text; height: Phone.theme.px(root.size); ink: root.ink; after: root.after
    }
    Row {
        id: plain
        visible: Phone.desk
        Words { text: root.text.slice(0, root.split); numbers: true; size: root.size * 0.75; color: root.ink }
        Words { text: root.text.slice(root.split); numbers: true; size: root.size * 0.75; color: root.after }
    }
}
