import QtQuick
import QtQuick.Shapes
import "../"
import "../services"
import "numerals.js" as Numerals

// The time, tall, the minutes in the accent as on the desktop. There is one of it: it stands across the lock, goes to half
// its size over the PIN pad, and from there to its corner on home. Between them
// it is only moved and scaled.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    readonly property real u: root.theme.scale
    property real pin: 0        // 0 across the lock, 1 over the PIN pad
    property real home: 0       // 1 on home, wherever it was
    readonly property string text: Time.clock(false, false)
    readonly property var set: Numerals.set(root.text, 77 * root.u, 236 * root.u, 19.5 * root.u, 12 * root.u)

    component Lines: ShapePath {
        fillColor: "transparent"; strokeWidth: 19.5 * root.u
        capStyle: ShapePath.FlatCap; joinStyle: ShapePath.RoundJoin
    }

    function mix(a, b, t) { return a + (b - a) * t }
    readonly property real lockSize: Math.min(1, 372 * root.u / root.set.width)
    readonly property real homeSize: 158 * root.u / Math.max(root.set.width, 300 * root.u)
    readonly property real size: root.mix(root.mix(root.lockSize, 0.5, root.pin), root.homeSize, root.home)
    x: root.mix((Phone.width - root.set.width * root.mix(root.lockSize, 0.5, root.pin)) / 2, 24 * root.u, root.home)
    y: root.mix(root.mix(112, 104, root.pin), 62, root.home) * root.u
    width: root.set.width * root.size; height: 236 * root.u * root.size

    Accessible.role: Accessible.StaticText
    Accessible.name: root.text

    Item {
        width: root.set.width; height: 236 * root.u
        transformOrigin: Item.TopLeft
        scale: root.size
        clip: true
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            Lines { strokeColor: PhoneLook.ink; PathSvg { path: root.set.hours.lines } }
            ShapePath { strokeWidth: -1; fillColor: PhoneLook.ink; PathSvg { path: root.set.hours.solids } }
            Lines { strokeColor: PhoneLook.accent; PathSvg { path: root.set.minutes.lines } }
            ShapePath { strokeWidth: -1; fillColor: PhoneLook.accent; PathSvg { path: root.set.minutes.solids } }
        }
        Repeater {
            model: root.set.dots
            Rectangle {
                required property var modelData
                width: 2 * 0.58 * 19.5 * root.u; height: width; radius: width / 2
                x: modelData.x - width / 2; y: modelData.y - width / 2
                color: PhoneLook.ink
            }
        }
    }
}
