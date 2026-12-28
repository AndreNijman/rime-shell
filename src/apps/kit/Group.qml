import QtQuick
import "../../"
import "../../mobile"

// Rows that belong together, on one rounded panel. Each row draws the line
// above it and rounds what it lights up where the panel ends (RowGround).
Rectangle {
    default property alias rows: column.data
    implicitHeight: column.implicitHeight
    visible: column.implicitHeight > 0
    radius: Phone.theme.px(26)
    color: PhoneLook.group
    Column { id: column; width: parent.width }
}
