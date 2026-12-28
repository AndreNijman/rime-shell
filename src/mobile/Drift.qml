import QtQuick
import QtQuick.Shapes

// Rime's mark, in one colour (src/assets/brand/rime-drift-symbol.svg).
Item {
    id: root
    property color ink
    height: width * 36.194 / 44
    Shape {
        width: 44; height: 36.194
        transformOrigin: Item.TopLeft
        scale: root.width / 44
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: root.ink; strokeColor: "transparent"
            PathSvg { path: "M17.327 0L34.654 10.003L0 30.011V10.003ZM44 6.183V26.191L26.673 36.194L9.346 26.191Z" }
        }
    }
}
