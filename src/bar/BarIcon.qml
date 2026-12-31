import QtQuick
import QtQuick.Shapes
import "../"
import "icons.js" as Icons

// One of the bar's line icons (icons.js), in `color`. `art` is an icon's
// drawing; `name` picks one by name. A picture only: the button round it
// carries the name a screen reader says.
Item {
    id: root
    property string name: ""
    property var    art: Icons.icon(root.name)
    property color  color: Theme.textPrimary
    property real   size: 18

    implicitWidth:  root.size
    implicitHeight: root.size

    Shape {
        width: 24; height: 24
        transformOrigin: Item.TopLeft
        scale: root.size / 24
        preferredRendererType: Shape.CurveRenderer

        component Line: ShapePath {
            fillColor: "transparent"
            strokeWidth: 1.75
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
        }
        Line { strokeColor: Qt.alpha(root.color, root.color.a * 0.35); PathSvg { path: root.art.d || "" } }
        Line { strokeColor: root.color; PathSvg { path: root.art.s || "" } }
        ShapePath {
            strokeWidth: -1
            fillColor: root.color
            PathSvg { path: root.art.f || "" }
        }
    }
}
