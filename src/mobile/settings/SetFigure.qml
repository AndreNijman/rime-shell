import QtQuick
import "../"
import "../../"
import "../../apps/kit"

// The one number a page is about, on its coloured block, and beside it what the
// number says.
Card {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property int value: 0
    property string head: ""
    property string detail: ""
    width: parent ? parent.width : 0
    block: true
    Accessible.role: Accessible.StaticText
    Accessible.name: root.value + ", " + root.head + ", " + root.detail
    Item {
        width: parent.width; height: digits.height
        Column {
            anchors { left: parent.left; right: digits.left; rightMargin: root.theme.px(PhoneLook.edge) }
            spacing: root.theme.px(PhoneLook.tight)
            Line { width: parent.width; text: root.head; size: PhoneLook.text.card; on: root.inks; lineHeight: 1.08 }
            Line { width: parent.width; visible: text !== ""; text: root.detail; size: PhoneLook.text.small; quiet: true; on: root.inks }
        }
        TallDigits {
            id: digits
            anchors.right: parent.right
            text: String(root.value); height: root.theme.px(164); wide: root.theme.px(root.value > 99 ? 50 : 60); stroke: root.theme.px(15); gap: root.theme.px(PhoneLook.gap)
            ink: root.inks.ink
        }
    }
}
