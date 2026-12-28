import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import "../"
import "../services"
import "../theme" as Tones
import "../theme/appicons.js" as Icons

// An app's icon. The apps a phone starts with have Rime's own (appicons.js), the
// others keep the shape their maker gave them, and one the theme knows nothing
// of is its first letter on a tile. Settings can have them all in the shell's
// own colour.
Item {
    id: root
    property var entry: null
    property string fallback: ""
    property string given: ""           // a picture that came with it, where there is no app
    property color behind: PhoneLook.backdrop       // what it stands on, as far as that is one colour
    readonly property string sign: root.entry ? Icons.signOf(root.entry.id) : ""
    readonly property bool drawn: root.sign === "cal" || root.sign === "clock"
    readonly property string source: {
        if (root.sign !== "") return root.drawn ? "" : Qt.resolvedUrl("icons/" + root.sign + ".png")
        IconService.revision
        return root.entry || root.given === "" ? IconService.forEntry(root.entry) : root.given
    }
    readonly property string title: (root.entry ? root.entry.name : root.fallback) || "?"
    readonly property bool tinted: SettingsService.iconStyle === "tinted"
    readonly property bool lettered: root.sign === "" && image.status !== Image.Ready

    // A colour of its own, the same every time: hue, saturation, lightness.
    readonly property var tiles: [
        [0.011, 0.51, 0.48], [0.777, 0.36, 0.48], [0.572, 0.19, 0.38], [0.543, 0.50, 0.35],
        PhoneLook.dark ? [0.594, 0.49, 0.46] : [0.595, 0.66, 0.32],     // by day the first is the panel itself
        [0.564, 0.48, 0.48], [0.981, 0.49, 0.46], [0.732, 0.34, 0.45], [0.513, 0.48, 0.35], [0.653, 0.51, 0.53],
        [0.926, 0.52, 0.46], [0.403, 0.63, 0.33], [0.041, 0.65, 0.47], [0.049, 0.47, 0.47]
    ]
    function tileOf(name) {
        let h = 7
        for (let i = 0; i < name.length; i++) h = (h * 31 + name.charCodeAt(i)) % 997
        const t = root.tiles[h % root.tiles.length]
        return Qt.hsla(t[0], t[1], t[2], 1)
    }

    component Tile: Shape {
        id: tile
        property color ground: "transparent"
        property color line: "transparent"
        property string path: Icons.tile(root.width, 0)
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath { fillColor: tile.ground; strokeColor: tile.line; strokeWidth: tile.line.a > 0 ? Phone.theme.px(1) : -1; PathSvg { path: tile.path } }
    }

    Loader {
        anchors.fill: parent
        active: root.lettered || root.tinted && root.sign === ""
        sourceComponent: Tile {
            ground: root.tinted ? Theme.accentContainer : root.tileOf(root.title)
            Text {
                anchors.centerIn: parent
                visible: root.lettered
                text: root.title.charAt(0).toUpperCase()
                color: root.tinted ? Theme.textOnAccentContainer : Theme.fixedLight
                font.family: PhoneLook.font; font.pixelSize: Math.max(7, Math.round(root.height * 0.46)); font.weight: Font.DemiBold
            }
        }
    }
    Item {
        id: art
        anchors.fill: parent
        // The tint is a shader: without one the icon keeps its colours, on the tinted tile.
        // It hangs on the source and not on the picture's status: a window that changes
        // scale loads its pictures again while Qt goes through its items, and a layer
        // that comes off there takes the shell with it.
        layer.enabled: root.tinted && (root.drawn || root.source !== "") && !Phone.painted
        layer.effect: MultiEffect { saturation: -1; colorization: 0.75; colorizationColor: Theme.textOnAccentContainer }
        Image {
            id: image
            anchors.centerIn: parent
            width: root.tinted && root.sign === "" ? Math.round(root.width * 0.72) : root.width; height: width
            source: root.source
            sourceSize: Qt.size(Math.max(1, width), Math.max(1, height))
            asynchronous: true
            fillMode: Image.PreserveAspectFit
        }
        Loader {
            anchors.fill: parent
            active: root.sign === "cal"
            sourceComponent: Tile {
                readonly property real unit: root.width / 64
                ground: Icons.groundOf("cal")
                Tile { ground: Icons.CALENDAR.head; path: Icons.tile(root.width, 0, 17 * parent.unit) }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 13 * parent.unit - baselineOffset
                    text: Qt.formatDate(Time.date, "ddd").toUpperCase(); color: Icons.CALENDAR.day
                    font.family: PhoneLook.font; font.pixelSize: Math.max(4, 11 * parent.unit); font.weight: Font.Bold
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 52 * parent.unit - baselineOffset
                    text: Time.date.getDate(); color: Icons.CALENDAR.date
                    font.family: PhoneLook.font; font.pixelSize: Math.max(8, 33 * parent.unit); font.weight: Font.DemiBold; font.letterSpacing: -1.2 * parent.unit
                }
            }
        }
        Loader {
            anchors.fill: parent
            active: root.sign === "clock"
            sourceComponent: Tile {
                ground: Icons.groundOf("clock")
                Shape {
                    width: 64; height: 64
                    transformOrigin: Item.TopLeft; scale: root.width / 64
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath { fillColor: "transparent"; strokeColor: Icons.WHITE; strokeWidth: 5; joinStyle: ShapePath.RoundJoin; capStyle: ShapePath.FlatCap
                                PathSvg { path: "M14 20L21.5 15.5V49" } }
                    ShapePath { fillColor: "transparent"; strokeColor: PhoneLook.accent; strokeWidth: 5
                                PathSvg { path: "M38.5 24a6.5 6.5 0 0 1 13 0V40a6.5 6.5 0 0 1-13 0Z" } }
                    ShapePath { fillColor: Icons.WHITE; strokeColor: "transparent"
                                PathSvg { path: "M27.3 26.5a2.7 2.7 0 1 0 5.4 0a2.7 2.7 0 1 0-5.4 0ZM27.3 38a2.7 2.7 0 1 0 5.4 0a2.7 2.7 0 1 0-5.4 0Z" } }
                }
            }
        }
    }
    // One so near what it stands on that its edge is lost has a line along it.
    readonly property color ground: root.sign !== "" ? Icons.groundOf(root.sign) : root.tileOf(root.title)
    Loader {
        anchors.fill: parent
        active: (root.sign !== "" || root.lettered) && !root.tinted && Tones.Colors.contrastRatio(root.ground, root.behind) < 1.25
        sourceComponent: Tile { line: Tones.Colors.luminance(root.behind) > 0.4 ? Qt.alpha(Icons.CALENDAR.date, 0.15) : Qt.alpha(Icons.WHITE, 0.25); path: Icons.tile(root.width, Phone.theme.px(1) / 2) }
    }
}
