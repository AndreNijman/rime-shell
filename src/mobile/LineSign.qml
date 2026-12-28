import QtQuick
import QtQuick.Shapes

// One of Rime's own line signs, drawn on a 24 by 24 grid with one even stroke.
Item {
    id: root
    property string name
    property color ink
    property real line: 2
    readonly property var paths: ({
        wifi: "M3.500 9.500a12.500 12.500 0 0 1 17 0M6.500 13a8 8 0 0 1 11 0",
        bt: "m7 8 10 8-5 4.500v-17L17 8 7 16",
        buds: "M9 4.500a4 4 0 1 0 0 8V19M15 4.500a4 4 0 1 1 0 8V19",
        cell: "M5 18v-3M10 18v-6M15 18V9M20 18V5",
        moon: "M19.500 14.200A8 8 0 0 1 9.800 4.500a8 8 0 1 0 9.700 9.700Z",
        leaf: "M5 19c0-9 5-14 14.500-14C19.500 14.500 14.500 19 8 17M5 19c2-4 5-7 9-9",
        dark: "M4 12a8 8 0 1 0 16 0a8 8 0 1 0 -16 0ZM12 4a8 8 0 0 1 0 16Z",
        plane: "m12 3 1.700 6.500L21 14v1.500l-7.300-2-.7 4.500 2 1.500V21l-3-1-3 1v-1.500l2-1.500-.7-4.500-7.300 2V14l7.300-4.500Z",
        sun: "M8 12a4 4 0 1 0 8 0a4 4 0 1 0 -8 0ZM12 3v1.500M12 19.500V21M3 12h1.500M19.500 12H21M5.600 5.600l1 1M17.400 17.400l1 1M5.600 18.400l1-1M17.400 6.600l1-1",
        vol: "M4.500 9.500v5h3.500l4.500 3.500V6L8 9.500ZM16 9a4 4 0 0 1 0 6M18.500 6.500a8 8 0 0 1 0 11",
        play: "M8 5.500v13l10.500-6.500Z",
        pause: "M8.500 6v12M15.500 6v12",
        next: "M6 6v12l8.500-6ZM18 6v12",
        prev: "M18 6v12l-8.500-6ZM6 6v12",
        power: "M12 3.500v8M7 6.500a8 8 0 1 0 10 0",
        gear: "M8.8 12a3.2 3.2 0 1 0 6.4 0a3.2 3.2 0 1 0 -6.4 0ZM12 3.500v2.700M12 17.800v2.700M3.500 12h2.700M17.800 12h2.700M6 6l1.900 1.900M16.100 16.100 18 18M6 18l1.900-1.900M16.100 7.900 18 6",
        night: "M3.5 17H20.5M7 17A5 5 0 0 1 17 17M12 5V8M4.6 9.6L6.7 11.7M19.4 9.6L17.3 11.7M8 20.5H16",
        cup: "M5 9H16V14.5A4.5 4.5 0 0 1 11.5 19H9.5A4.5 4.5 0 0 1 5 14.5ZM16 10.5H17.5A2.5 2.5 0 0 1 17.5 15.5H16M8.5 3.5V5.5M12.5 3.5V5.5",
        mute: "M4.5 9.5V14.5H8L12.5 18V6L8 9.5ZM16 9.5L21 14.5M21 9.5L16 14.5",
        down: "M6.5 9.5L12 15L17.5 9.5",
        up: "M6.5 14.5L12 9L17.5 14.5",
        torch: "M8 3.5H16V7.5L14 10.5V20A1 1 0 0 1 13 21H11A1 1 0 0 1 10 20V10.5L8 7.5ZM12 13.5V15",
        erase: "M9 6H18.5A1.5 1.5 0 0 1 20 7.5V16.5A1.5 1.5 0 0 1 18.5 18H9L4 12ZM11.5 9.8L16 14.3M16 9.8L11.5 14.3",
        go:    "M5 12H18.5M13 6.5L18.5 12L13 17.5",
        search: "M17.1 10.8A6.3 6.3 0 1 1 4.5 10.8A6.3 6.3 0 1 1 17.1 10.8ZM15.6 15.6L20 20",
        close: "M6.5 6.5L17.5 17.5M17.5 6.5L6.5 17.5"
    })
    // What of it is solid, and the ones with a heavier line.
    readonly property var solid: ({
        wifi: "M10.3 17.3a1.7 1.7 0 1 0 3.4 0a1.7 1.7 0 1 0 -3.4 0Z",
        dark: "M12 4a8 8 0 0 1 0 16Z",
        vol: "M4.500 9.500v5h3.500l4.500 3.500V6L8 9.500Z",
        play: "M8 5.500v13l10.500-6.500Z",
        next: "M6 6v12l8.500-6Z",
        prev: "M18 6v12l-8.500-6Z",
        mute: "M4.5 9.5V14.5H8L12.5 18V6L8 9.5Z"
    })
    readonly property var heavy: ({ cell: 1.4, pause: 1.9, plane: 0.85 })
    Shape {
        width: 24; height: 24
        transformOrigin: Item.TopLeft
        scale: root.width / 24
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.ink; strokeWidth: root.line * (root.heavy[root.name] ?? 1)
            capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
            PathSvg { path: root.paths[root.name] ?? "" }
        }
        ShapePath {
            fillColor: root.solid[root.name] ? root.ink : "transparent"
            strokeColor: "transparent"
            PathSvg { path: root.solid[root.name] ?? "" }
        }
    }
}
