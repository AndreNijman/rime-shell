import QtQuick
import "../"

// A raised card in a panel: its children in a column.
BarPart {
    id: root
    default property alias content: inner.data
    property real pad: root.theme.px(14)
    property alias gap: inner.spacing
    implicitHeight: inner.implicitHeight + 2 * root.pad
    height: implicitHeight
    Rectangle { anchors.fill: parent; radius: Math.max(0, root.theme.cornerRadius - root.theme.px(3)); color: Theme.surfaceRaised }
    Column {
        id: inner
        x: root.pad; y: root.pad
        width: root.width - 2 * root.pad
        spacing: root.theme.px(14)
    }
}
