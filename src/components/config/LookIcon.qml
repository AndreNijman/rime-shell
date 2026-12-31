import QtQuick
import QtQuick.Shapes
import "../../"
import "look-icons.js" as Icons

// One of the Settings window's line icons (look-icons.js), in `color`. Drawn
// here and not by the bar's BarIcon: with the classic bar nothing of src/bar
// may be read. A picture only: the control round it carries the name a screen
// reader says.
Item {
    id: root
    property string name: ""
    property color  color: Theme.textPrimary
    property real   size: 18
    readonly property var art: Icons.icon(root.name)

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
