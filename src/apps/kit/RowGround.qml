import QtQuick
import "../../"
import "../../mobile"

// What is behind a row: the line above it, and the light under a finger, which
// goes from one edge of the page to the other. A row that follows a line of
// words says it is `first` itself; in a Group its own place does.
Item {
    id: root
    property bool pressed: false
    property real inset: 0              // where the line starts: at the words, beside an app's icon
    property real side: Phone.theme.px(PhoneLook.margin)
    property bool first: root.parent.y <= 0
    anchors.fill: parent
    Rectangle { visible: root.pressed; x: -root.side; width: parent.width + 2 * root.side; height: parent.height; color: PhoneLook.pageRaised }
    Rectangle { visible: !root.first; x: root.inset; width: parent.width - x; height: 1; color: PhoneLook.pageDivider }
}
