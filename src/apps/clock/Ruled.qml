import QtQuick
import "../../mobile"

// A row of a page where something is set up: no card, a thin line under it, and above it if it is the first.
Item {
    property bool first: false
    width: parent ? parent.width : 0; height: Phone.theme.px(76)
    Rectangle { visible: parent.first; width: parent.width; height: Math.max(1, Phone.theme.px(1)); color: Look.outline }
    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: Math.max(1, Phone.theme.px(1)); color: Look.outline }
}
