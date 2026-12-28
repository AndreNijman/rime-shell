import QtQuick
import Quickshell.Widgets

// A filled box that cuts what is in it to its rounded corners. Rounding a
// picture takes a shader: drawn by the processor (Phone.painted) the corners are
// square.
Item {
    id: root
    property real radius: 0
    property color color: "transparent"
    default property alias inside: inner.data

    ClippingRectangle { id: round; anchors.fill: parent; visible: !Phone.painted; radius: root.radius; color: root.color }
    Rectangle { id: plain; anchors.fill: parent; visible: Phone.painted; color: root.color; clip: true }
    Item { id: inner; parent: Phone.painted ? plain : round.contentItem; anchors.fill: parent }
}
