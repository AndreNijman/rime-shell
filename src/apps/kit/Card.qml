import QtQuick
import "../../"
import "../../mobile"

// A panel around a column of things that are not rows (those go in a Group).
Rectangle {
    id: root
    default property alias content: column.data
    property int pad: Phone.theme.px(17)
    implicitHeight: column.implicitHeight + 2 * root.pad
    radius: Phone.theme.px(26)
    color: PhoneLook.group
    Column {
        id: column
        x: root.pad; y: root.pad
        width: root.width - 2 * root.pad
        spacing: Phone.theme.px(8)
    }
}
