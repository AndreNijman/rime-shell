import QtQuick
import QtQuick.Shapes

// ─────────────────────────────────────────────────────────────────────────────
// RimeMark — the Rime Drift mark, drawn as vectors.
//
// One ice hexagon, pointy side up, cut along the 30° lattice line through its
// centre; the top plate has slid one lattice step down and to the left along
// the cut, with an open gap across it. Two identical plates, the second turned
// 180°. The whole mark is ONE colour: the accent, or, where the accent would
// vanish into what the mark sits on, the ink. It is drawn as vectors (the
// geometry renderer, multisampled) at any size, and it follows the wallpaper the
// moment the palette changes. The bar and Settings → About draw it on every
// build.
//
// GEOMETRY. The numbers below are the masters in src/assets/brand/
// rime-drift-symbol.svg (and -small.svg, used at 24 px and below, where each
// plate is cut back from the cut so the gap survives), copies of rime-os
// files/branding/ridge/src. viewBox 0 0 44 36.194, fitted inside the item and
// centred. tests/run-rime-mark-test.sh fails if these numbers and those files
// ever disagree.
//
// NO THEME IMPORT, on purpose: the caller passes the colours, so the login
// screen (rime-greet, which loads components from this tree) can draw the same
// mark with its own palette.
// ─────────────────────────────────────────────────────────────────────────────
Item {
    id: root

    // The mark's colour. Rime Blue by default, the shell's live accent where
    // the shell draws it (Theme.active).
    property color accent: root.brandAccent
    readonly property color brandAccent: "#91C2DC"
    // What the mark sits on (callers pass the surface behind it).
    property color surface: "#212224"
    // The ink of that surface (callers pass Theme.text): the mark's colour when
    // the accent is within CIE76 dE `minSeparation` of the surface. Measured
    // over tests/fixtures/palettes-matugen-4.2.0.json: every shipped palette's
    // active is at dE >= 60.3 from its own surface (the light Rime wallpaper
    // palette #000613 on #faf9fb: 96.6), so the fallback is for a wallpaper
    // that gives an accent close to its surface, not for any shipped one.
    property color foreground: "#FAFAFA"
    readonly property real minSeparation: 15
    // The small master at 24 px and below (brand: minimum 16 px).
    property bool small: Math.min(root.width, root.height) <= 24

    implicitWidth: 24
    implicitHeight: 20

    Accessible.role: Accessible.Graphic
    Accessible.name: "Rime"

    readonly property real vbW: 44
    readonly property real vbH: 36.194
    // Corners [x, y] in master units: the top plate, then the bottom plate.
    readonly property var masterPlates: [
        [[17.327, 0], [34.654, 10.003], [0, 30.011], [0, 10.003]],
        [[44, 6.183], [44, 26.191], [26.673, 36.194], [9.346, 26.191]]
    ]
    readonly property var smallPlates: [
        [[17.327, 0], [33.804, 9.512], [0, 29.029], [0, 10.003]],
        [[44, 7.165], [44, 26.191], [26.673, 36.194], [10.196, 26.682]]
    ]
    readonly property var plates: root.small ? root.smallPlates : root.masterPlates

    // Fit the viewBox inside the item, centred.
    readonly property real _s: Math.min(root.width / vbW, root.height / vbH)
    readonly property real _ox: (root.width - vbW * _s) / 2
    readonly property real _oy: (root.height - vbH * _s) / 2

    // Plate i as an SVG path in item pixels.
    function _plate(i) {
        const p = root.plates[i]
        let d = ""
        for (let k = 0; k < p.length; k++)
            d += (k ? "L" : "M") + (root._ox + p[k][0] * root._s) + " " + (root._oy + p[k][1] * root._s)
        return d + "Z"
    }

    // CIE76 colour difference: sRGB in, Lab (D65) underneath.
    function _lab(c) {
        const lin = v => v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4)
        const r = lin(c.r), g = lin(c.g), b = lin(c.b)
        const f = t => t > 0.008856 ? Math.cbrt(t) : 7.787 * t + 16 / 116
        const x = f((0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047)
        const y = f(0.2126 * r + 0.7152 * g + 0.0722 * b)
        const z = f((0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883)
        return [116 * y - 16, 500 * (x - y), 200 * (y - z)]
    }
    function deltaE(a, b) {
        const p = root._lab(a), q = root._lab(b)
        return Math.hypot(p[0] - q[0], p[1] - q[1], p[2] - q[2])
    }

    // What the mark is actually filled with: the accent, or the ink when the
    // accent would vanish into the surface (the brand's mono rule).
    readonly property color drawnAccent: root.deltaE(root.accent, root.surface) >= root.minSeparation
                                         ? root.accent : root.foreground

    // The fill each plate gets, 0 top, 1 bottom: what tests read back.
    function plateColor(i) { return root.drawnAccent }

    Shape {
        id: shape
        anchors.fill: parent
        // The geometry renderer, as for Origin before it: it triangulates the
        // straight-edged plates exactly, and the 8x multisampled layer gives
        // the edges their anti-aliasing.
        preferredRendererType: Shape.GeometryRenderer
        layer.enabled: true
        layer.samples: 8

        // One PathSvg string per plate, rebuilt whole when the size changes.
        ShapePath {
            objectName: "top"
            strokeWidth: -1
            strokeColor: "transparent"
            fillColor: root.plateColor(0)
            PathSvg { path: root._plate(0) }
        }
        ShapePath {
            objectName: "bottom"
            strokeWidth: -1
            strokeColor: "transparent"
            fillColor: root.plateColor(1)
            PathSvg { path: root._plate(1) }
        }
    }
}
