import QtQuick
import "../../"
import "../../mobile"

// Round corners for something that can't have its own, such as the live picture:
// drawn round it in the colour of the page, which costs no layer and no shader.
Rectangle {
    property real corner: Phone.theme.px(PhoneLook.corner.card)
    property color ground: PhoneLook.page
    readonly property real thick: Math.ceil(corner * 0.45)
    anchors { fill: parent; margins: -thick }
    color: "transparent"; radius: corner + thick
    border { width: thick; color: ground }
}
