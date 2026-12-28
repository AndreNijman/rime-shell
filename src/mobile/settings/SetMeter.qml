import QtQuick
import "../"
import "../../"

// How much of a thing is taken, across the page.
Rectangle {
    property real value: 0
    width: parent ? parent.width : 0; height: Phone.theme.px(12); radius: Phone.theme.px(3); color: PhoneLook.pageHigh
    Rectangle { width: Math.max(2 * radius, parent.width * Math.max(0, Math.min(1, parent.value))); height: parent.height; radius: parent.radius; color: PhoneLook.appAccent }
}
