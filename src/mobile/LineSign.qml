import QtQuick
import QtQuick.Shapes

// One of Rime's own line signs, drawn on a 24 by 24 grid with one even stroke.
Item {
    id: root
    property string name
    property color ink
    property real line: 2
    readonly property var paths: ({
        torch: "M8 3.5H16V7.5L14 10.5V20A1 1 0 0 1 13 21H11A1 1 0 0 1 10 20V10.5L8 7.5ZM12 13.5V15",
        erase: "M9 6H18.5A1.5 1.5 0 0 1 20 7.5V16.5A1.5 1.5 0 0 1 18.5 18H9L4 12ZM11.5 9.8L16 14.3M16 9.8L11.5 14.3",
        go:    "M5 12H18.5M13 6.5L18.5 12L13 17.5",
        search: "M17.1 10.8A6.3 6.3 0 1 1 4.5 10.8A6.3 6.3 0 1 1 17.1 10.8ZM15.6 15.6L20 20",
        close: "M6.5 6.5L17.5 17.5M17.5 6.5L6.5 17.5"
    })
    Shape {
        width: 24; height: 24
        transformOrigin: Item.TopLeft
        scale: root.width / 24
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.ink; strokeWidth: root.line
            capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
            PathSvg { path: root.paths[root.name] ?? "" }
        }
    }
}
