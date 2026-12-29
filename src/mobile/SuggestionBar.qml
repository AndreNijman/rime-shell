import QtQuick
import "../"

// The line above the keys: emoji at its left end, then up to three words, the
// likeliest in the middle. For the word being typed, or before its first letter
// for the next one; Paste where something was copied and nothing is typed yet.
// Where no word can be guessed, the last emoji. It is as high as ever with all of
// them, or the app above would move with every letter.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    implicitHeight: root.theme.px(44)
    property bool wiping: false         // the finger is still on it, and can bring them back itself
    property bool smiles: false         // the emoji are where the keys were
    signal turned()
    readonly property bool undo: OskService.wiped > 0 && !root.wiping
    readonly property bool paste: Suggest.paste && !root.undo
    // Said by one cell in the middle, or by all three.
    readonly property string says: root.undo ? "Undo" : root.paste ? "Paste" : ""
    readonly property bool faces: root.says === "" && Suggest.list.length === 0 && Suggest.ahead
    readonly property var last: Suggest.recent.concat(["👍", "😂", "❤️"].filter(e => Suggest.recent.indexOf(e) < 0)).slice(0, 3)

    TouchButton {
        id: smile
        width: root.theme.px(52); height: root.height
        radius: root.theme.px(PhoneLook.corner.key)
        name: root.smiles ? "Letters" : "Emoji"
        onTapped: root.turned()
        LineSign { anchors.centerIn: parent; width: root.theme.px(23); height: width; name: "smile"; line: 1.8; ink: root.smiles ? PhoneLook.ink : PhoneLook.second }
    }
    Repeater {
        model: 3
        TouchButton {
            id: cell
            required property int index
            readonly property string says: root.says !== "" ? (index === 1 ? root.says : "")
                                         : root.faces ? root.last[index] : Suggest.list[[1, 0, 2][index]] ?? ""
            readonly property real span: (root.width - smile.width) / 3
            x: smile.width + index * span; width: span; height: root.height
            radius: root.theme.px(PhoneLook.corner.key)
            enabled: says !== ""; opacity: 1
            name: says
            Accessible.ignored: says === ""
            onTapped: if (root.undo) OskService.unwipe(true); else if (root.paste) Suggest.pasteIt()
                      else if (root.faces) Suggest.smile(says); else Suggest.pick(says)
            Text {
                anchors.centerIn: parent
                width: Math.min(implicitWidth, parent.width - root.theme.px(12)); elide: Text.ElideMiddle
                text: cell.says; textFormat: Text.PlainText
                // What is typed counts for more than what might be.
                color: cell.index === 1 && !(Suggest.ahead && root.says === "") ? PhoneLook.ink : PhoneLook.second
                font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.row)
                font.weight: cell.index === 1 && !(Suggest.ahead && root.says === "") ? Font.DemiBold : Font.Normal
            }
            Rectangle {
                visible: cell.index > 0 && root.says === "" && !root.faces && Suggest.list.length > 1
                anchors.verticalCenter: parent.verticalCenter
                width: 1; height: root.theme.px(20); color: PhoneLook.raised
            }
        }
    }
}
