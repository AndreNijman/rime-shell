import QtQuick
import "../../"
import "../../mobile"

// A block, for the one thing that is not part of the page around it, such as a
// question from an agent: it runs from one edge of the page to the other, and
// its words keep the page's margin.
Item {
    id: root
    default property alias content: column.data
    property color color: PhoneLook.pageRaised
    property int pad: Phone.theme.px(18)
    property real side: Phone.theme.px(PhoneLook.margin)      // from here to the page's edge
    implicitHeight: column.implicitHeight + 2 * root.pad
    Rectangle { x: -root.side; width: parent.width + 2 * root.side; height: parent.height; color: root.color }
    Column {
        id: column
        y: root.pad
        width: root.width
        spacing: Phone.theme.px(8)
    }
}
