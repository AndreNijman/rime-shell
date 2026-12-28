import QtQuick
import QtQuick.Effects
import "../"
import "../services"

// An app's icon on a tile of its own, so that a screen of them is even whoever
// drew them; its first letter where the theme has none. Settings can have them
// all in the shell's own colour.
Item {
    id: root
    property var entry: null
    property string fallback: ""
    property string given: ""           // a picture that came with it, where there is no app
    readonly property string source: { IconService.revision; return root.entry || root.given === "" ? IconService.forEntry(root.entry) : root.given }
    readonly property string title: (root.entry ? root.entry.name : root.fallback) || "?"
    readonly property bool tinted: SettingsService.iconStyle === "tinted"
    readonly property bool lettered: image.status !== Image.Ready

    // A colour of its own, the same every time: hue, saturation, lightness.
    readonly property var tiles: [
        [0.011, 0.51, 0.48], [0.777, 0.36, 0.48], [0.572, 0.19, 0.38], [0.543, 0.50, 0.35], [0.594, 0.49, 0.46],
        [0.564, 0.48, 0.48], [0.981, 0.49, 0.46], [0.732, 0.34, 0.45], [0.513, 0.48, 0.35], [0.653, 0.51, 0.53],
        [0.926, 0.52, 0.46], [0.403, 0.63, 0.33], [0.041, 0.65, 0.47], [0.049, 0.47, 0.47]
    ]
    function tileOf(name) {
        let h = 7
        for (let i = 0; i < name.length; i++) h = (h * 31 + name.charCodeAt(i)) % 997
        const t = root.tiles[h % root.tiles.length]
        return Qt.hsla(t[0], t[1], t[2], 1)
    }

    Rectangle {
        anchors.fill: parent
        radius: width * 0.33
        color: root.tinted ? Theme.accentContainer : root.lettered ? root.tileOf(root.title) : Theme.surfaceHigh
        Text {
            anchors.centerIn: parent
            visible: root.lettered
            text: root.title.charAt(0).toUpperCase()
            color: root.tinted ? Theme.textOnAccentContainer : Theme.fixedLight
            font.family: PhoneLook.font; font.pixelSize: Math.max(7, Math.round(root.height * 0.46)); font.weight: Font.DemiBold
        }
    }
    Image {
        id: image
        anchors.centerIn: parent
        width: Math.round(root.width * 0.72); height: width
        source: root.source
        sourceSize: Qt.size(Math.max(1, width), Math.max(1, height))
        asynchronous: true
        fillMode: Image.PreserveAspectFit
        // The tint is a shader: without one the icon keeps its colours, on the tinted tile.
        layer.enabled: root.tinted && !root.lettered && !Phone.painted
        layer.effect: MultiEffect { saturation: -1; colorization: 0.75; colorizationColor: Theme.textOnAccentContainer }
    }
}
