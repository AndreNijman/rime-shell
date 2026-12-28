import QtQuick
import "../../"
import "../../mobile"

// How far something is. It moves when the helper says so and draws nothing
// in between.
Rectangle {
    id: root
    property real value: 0
    height: Phone.theme.px(6); radius: height / 2
    color: PhoneLook.pageHigh
    Rectangle { width: Math.max(height, parent.width * Math.min(1, root.value)); height: parent.height; radius: height / 2; color: PhoneLook.pageButton }
    Accessible.role: Accessible.ProgressBar
}
