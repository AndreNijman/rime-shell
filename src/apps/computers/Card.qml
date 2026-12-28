import QtQuick
import "../../"
import "../../mobile"

// A raised panel around a column of things.
Rectangle {
    id: root
    default property alias content: column.data
    property int pad: Phone.theme.px(16)
    implicitHeight: column.implicitHeight + 2 * root.pad
    radius: Phone.theme.px(24)
    color: Theme.surfaceRaised
    Column {
        id: column
        x: root.pad; y: root.pad
        width: root.width - 2 * root.pad
        spacing: Phone.theme.px(8)
    }
}
