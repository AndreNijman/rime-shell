import QtQuick
import "../"
import "../../"

// What is behind a row: the line above it, and the light under a finger, which
// reaches out nearly to the card's edge.
Item {
    id: root
    property bool pressed: false
    property bool lined: true
    property real start: 0              // of the line: at the words, beside a symbol
    readonly property real reach: Phone.theme.px(PhoneLook.pad - PhoneLook.tight)
    anchors.fill: parent
    Rectangle { visible: root.lined && !root.pressed; x: root.start; width: parent.width - x; height: 1; color: PhoneLook.pageDivider }
    Rectangle { visible: root.pressed; x: -root.reach; width: parent.width + 2 * root.reach; height: parent.height; radius: Phone.theme.px(PhoneLook.corner.inner); color: PhoneLook.pageHigh }
}
