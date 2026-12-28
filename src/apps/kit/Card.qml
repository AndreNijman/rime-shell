import QtQuick
import "../../"
import "../../mobile"

// A round card, for what is not a list. `block` is the coloured one, for the
// one thing on a page that matters most, and a page has one at most: what
// stands on it takes its colours from `inks`. It reaches out to the page's
// edge, and its words keep clear of its corners.
Item {
    id: root
    default property alias content: column.data
    property bool block: false
    property color color: root.block ? PhoneLook.block : PhoneLook.pageRaised
    readonly property var inks: root.block ? ({ ink: PhoneLook.blockInk, second: PhoneLook.blockSecond, off: PhoneLook.block, on: PhoneLook.blockInk, inkOn: PhoneLook.block, line: PhoneLook.blockInk }) : null
    property alias spacing: column.spacing
    property int pad: Phone.theme.px(PhoneLook.pad)
    property real reach: Phone.theme.px(PhoneLook.inset - PhoneLook.edge)      // past the page's words, on both sides
    implicitHeight: column.implicitHeight + 2 * root.pad
    Rectangle { x: -root.reach; width: parent.width + 2 * root.reach; height: parent.height; radius: Phone.theme.px(root.block ? PhoneLook.corner.card : PhoneLook.corner.group); color: root.color }
    Column {
        id: column
        x: root.pad - root.reach; y: root.pad
        width: root.width - 2 * x
        spacing: Phone.theme.px(PhoneLook.tight)
    }
}
