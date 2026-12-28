import QtQuick
import QtQuick.Shapes
import "../"

// What everything grows out of: a piece of the screen's edge around the camera,
// `wide` and `deep`, that leaves the edge in two inside corners. A box and two
// corners that never change, so no frame has a shape to work out.
Item {
    id: root
    property real wide: 0
    property real deep: 0
    property real corner: Phone.theme.px(30)
    property color color: PhoneLook.surface
    property bool low: false            // out of the bottom edge instead
    readonly property real shoulder: Math.min(Phone.theme.px(18), root.deep / 2)
    rotation: root.low ? 180 : 0

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.wide; height: root.deep
        color: root.color
        bottomLeftRadius: Math.max(0, Math.min(root.corner, root.deep - root.shoulder, root.wide / 2)); bottomRightRadius: bottomLeftRadius
    }
    Repeater {
        model: [-1, 1]
        Shape {
            id: side
            required property int modelData
            // A hair into the box, or the wallpaper shows between them.
            x: root.width / 2 + modelData * (root.wide / 2 + root.shoulder - 0.5) - (modelData > 0 ? 18 : 0)
            width: 18; height: 18
            transformOrigin: modelData > 0 ? Item.TopRight : Item.TopLeft
            scale: root.shoulder / 18
            visible: root.wide < root.width
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                fillColor: root.color; strokeColor: "transparent"
                PathSvg { path: side.modelData < 0 ? "M0 0A18 18 0 0 1 18 18V0Z" : "M18 0A18 18 0 0 0 0 18V0Z" }
            }
        }
    }
}
