import QtQuick
import "../../"
import "../../mobile"

// What is behind a row of a Group: the line above it, and the light under a
// finger, round where the panel is. In a list, `first` and `last` say where
// that is; in a Group the row's own place does.
Item {
    id: root
    property bool pressed: false
    property real inset: Phone.theme.px(62)
    property bool first: root.parent.y <= 0
    property bool last: root.parent.parent !== null && root.parent.y + root.parent.height >= root.parent.parent.height - 0.5
    readonly property real above: root.first ? Phone.theme.px(26) : 0
    readonly property real below: root.last ? Phone.theme.px(26) : 0
    anchors.fill: parent
    Rectangle {
        anchors.fill: parent; visible: root.pressed; color: PhoneLook.pageRaised
        topLeftRadius: root.above; topRightRadius: root.above; bottomLeftRadius: root.below; bottomRightRadius: root.below
    }
    Rectangle { visible: !root.first; x: root.inset; width: parent.width - x; height: 1; color: PhoneLook.pageDivider }
}
