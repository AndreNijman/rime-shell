import QtQuick
import "../"
import "../../"
import "../../apps/kit"

// What is left in a few things, on the page's coloured block: Rime's tall
// digits, with a word under each. `levels` is [{ value, word, low }].
Card {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property var levels: []
    width: parent ? parent.width : 0
    block: true
    Row {
        width: parent.width
        Repeater {
            model: root.levels
            Column {
                id: one
                required property var modelData
                readonly property string word: modelData.word + (modelData.low ? ", low" : "")
                width: parent.width / Math.max(1, root.levels.length)
                spacing: root.theme.px(PhoneLook.gap)
                Accessible.role: Accessible.StaticText
                Accessible.name: one.word + ", " + modelData.value + "%"
                TallDigits { text: String(one.modelData.value); height: root.theme.px(92); wide: root.theme.px(34); stroke: root.theme.px(8.5); gap: root.theme.px(7); ink: root.inks.ink }
                Line { width: parent.width; text: one.word; size: PhoneLook.text.small; quiet: true; on: root.inks }
            }
        }
    }
}
