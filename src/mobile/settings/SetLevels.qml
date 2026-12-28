import QtQuick
import "../"
import "../../"
import "../../apps/kit"

// What is left in a few things, as Rime's tall digits with a word under each.
// `levels` is [{ value, word, low }].
Row {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property var levels: []
    spacing: root.theme.px(38)
    topPadding: root.theme.px(24); bottomPadding: root.theme.px(24)
    Repeater {
        model: root.levels
        Column {
            required property var modelData
            spacing: root.theme.px(9)
            Accessible.role: Accessible.StaticText
            Accessible.name: modelData.word + ", " + modelData.value + "%"
            TallDigits {
                text: String(modelData.value); height: root.theme.px(78); wide: root.theme.px(34); stroke: root.theme.px(8); gap: root.theme.px(7)
                ink: modelData.low ? PhoneLook.unread : PhoneLook.pageInk
            }
            Line { text: modelData.word; size: PhoneLook.text.plain; quiet: true }
        }
    }
}
