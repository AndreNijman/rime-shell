import QtQuick
import "../../"
import "../../mobile"

// How far something is. It moves when the helper says so and draws nothing
// in between.
Rectangle {
    id: root
    property real value: 0
    height: Phone.theme.px(6); radius: height / 2
    color: Theme.surfaceHigh
    Rectangle { width: Math.max(parent.height, parent.width * Math.min(1, root.value)); height: parent.height; radius: height / 2; color: Theme.active }
    Accessible.role: Accessible.ProgressBar
}
