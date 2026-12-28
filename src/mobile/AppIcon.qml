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
    readonly property string source: { IconService.revision; return IconService.forEntry(root.entry) }
    readonly property string title: (root.entry ? root.entry.name : root.fallback) || "?"
    readonly property bool tinted: SettingsService.iconStyle === "tinted"
    readonly property bool lettered: image.status !== Image.Ready

    // A colour of its own, the same every time.
    function hueOf(name) {
        let h = 7
        for (let i = 0; i < name.length; i++) h = (h * 31 + name.charCodeAt(i)) % 997
        return (h % 12) / 12
    }

    Rectangle {
        anchors.fill: parent
        radius: width * 0.33
        color: root.tinted ? Theme.accentContainer : root.lettered ? Qt.hsla(root.hueOf(root.title), 0.42, 0.38, 1) : Theme.surfaceHigh
        Text {
            anchors.centerIn: parent
            visible: root.lettered
            text: root.title.charAt(0).toUpperCase()
            color: root.tinted ? Theme.textOnAccentContainer : Theme.fixedLight
            font.family: Theme.fontUi; font.pixelSize: Math.max(7, Math.round(root.height * 0.46)); font.weight: Font.DemiBold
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
        layer.enabled: root.tinted && !root.lettered
        layer.effect: MultiEffect { saturation: -1; colorization: 0.75; colorizationColor: Theme.textOnAccentContainer }
    }
}
