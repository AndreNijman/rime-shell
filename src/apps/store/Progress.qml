import QtQuick
import "../../"
import "../../mobile"

// How far something is. It moves when the helper says so and draws nothing
// in between.
Rectangle {
    id: root
    property real value: 0
    height: Phone.theme.px(5)
    color: PhoneLook.pageHigh
    Rectangle { width: parent.width * Math.min(1, root.value); height: parent.height; color: PhoneLook.appAccent }
    Accessible.role: Accessible.ProgressBar
}
