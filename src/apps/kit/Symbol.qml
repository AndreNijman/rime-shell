import QtQuick
import QtQuick.Window
import "../../"
import "../../mobile"
import "symbols.js" as Symbols

// One of Rime's line drawings by its name in symbols.js, or else a character
// of the shell's icon font. `size` is the drawing's square.
Item {
    id: root
    property string glyph: ""
    property int size: 24
    property real weight: 1.9
    property color color: PhoneLook.pageInk
    readonly property bool drawn: Symbols.has(root.glyph)
    implicitWidth: Phone.theme.px(root.size); implicitHeight: implicitWidth

    Image {
        anchors.fill: parent; visible: root.drawn
        sourceSize: Qt.size(Math.ceil(root.width * Screen.devicePixelRatio), Math.ceil(root.height * Screen.devicePixelRatio))
        source: root.drawn && root.glyph !== "" ? Symbols.source(root.glyph, "#" + root.color.toString().slice(-6), root.weight) : ""
    }
    Text { anchors.centerIn: parent; visible: !root.drawn; text: root.drawn ? "" : root.glyph; color: root.color; font.family: Theme.fontIcon; font.pixelSize: Phone.theme.fs(root.size) }
}
