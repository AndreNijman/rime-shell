import QtQuick
import QtQuick.Shapes
import "../"
import "numerals.js" as Numerals

// Rime's tall numerals: digits and colons at any height, what is before the
// first colon in one colour and what is after it in the other. Its width follows.
// Nothing here moves by itself; scale the item to move it, not its height.
//
//     TallDigits { text: "4:59"; height: 236 }
Item {
    id: root
    property string text
    property color ink: PhoneLook.ink               // before the colon, and the colon
    property color after: PhoneLook.accent
    // The clock's own proportions; a level that stands alone is a little wider.
    property real wide: root.height * 77 / 236
    property real stroke: root.height * 19.5 / 236
    property real gap: root.height * 12 / 236
    readonly property var set: Numerals.set(root.text, root.wide, root.height, root.stroke, root.gap)
    implicitWidth: root.set.width; implicitHeight: 236
    clip: true          // the foot of a 7 is cut off there

    Accessible.role: Accessible.StaticText
    Accessible.name: root.text

    component Lines: ShapePath {
        fillColor: "transparent"; strokeWidth: root.stroke
        capStyle: ShapePath.FlatCap; joinStyle: ShapePath.RoundJoin
    }
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        Lines { strokeColor: root.ink; PathSvg { path: root.set.hours.lines } }
        ShapePath { strokeWidth: -1; fillColor: root.ink; PathSvg { path: root.set.hours.solids } }
        Lines { strokeColor: root.after; PathSvg { path: root.set.minutes.lines } }
        ShapePath { strokeWidth: -1; fillColor: root.after; PathSvg { path: root.set.minutes.solids } }
    }
    Repeater {
        model: root.set.dots
        Rectangle {
            required property var modelData
            width: 2 * 0.58 * root.stroke; height: width; radius: width / 2
            x: modelData.x - width / 2; y: modelData.y - width / 2
            color: root.ink
        }
    }
}
