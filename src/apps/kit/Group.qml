import QtQuick

// Rows that belong together, straight on the page. Each row draws the line
// above it (RowGround), so there is one between every two and none outside.
Item {
    default property alias rows: column.data
    implicitHeight: column.implicitHeight
    Column { id: column; width: parent.width }
}
