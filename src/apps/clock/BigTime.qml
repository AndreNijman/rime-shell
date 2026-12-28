import QtQuick
import "../../"

// A time to read from across a room: what is before the first colon in the colour of words, the rest in the accent.
Row {
    id: root
    property string text
    property int size: 100
    property bool quiet: false
    readonly property int split: root.text.indexOf(":") + 1
    Words { text: root.text.slice(0, root.split); numbers: true; size: root.size; quiet: root.quiet }
    Words { text: root.text.slice(root.split); numbers: true; size: root.size; color: root.quiet ? Theme.textSecondary : Theme.accentText }
}
