import QtQuick
import "../../"
import "../../mobile"

// What is behind a row on its card: the line above it, and the light under a
// finger. A row outside a Group says itself whether it is `first`; in a Group
// its own place does.
Item {
    id: root
    property bool pressed: false
    property real inset: Phone.theme.px(PhoneLook.pad + PhoneLook.edge - PhoneLook.inset)     // where the line starts: at the words, beside a symbol or an app's icon
    readonly property real end: Phone.theme.px(PhoneLook.pad + PhoneLook.edge - PhoneLook.inset)
    readonly property real reach: Phone.theme.px(PhoneLook.inset - PhoneLook.edge - PhoneLook.tight)
    property bool first: root.parent.y <= 0
    anchors.fill: parent
    Rectangle { visible: !root.first && !root.pressed; x: root.inset; width: parent.width - x - root.end; height: 1; color: PhoneLook.pageDivider }
    Rectangle { visible: root.pressed; x: -root.reach; width: parent.width + 2 * root.reach; height: parent.height; radius: Phone.theme.px(PhoneLook.corner.inner); color: PhoneLook.pageHigh }
}
