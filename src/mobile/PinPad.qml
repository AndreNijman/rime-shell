import QtQuick
import "../"

// Ten large digits, backspace and enter.
Grid {
    id: root
    readonly property ThemeSet theme: Phone.theme
    signal typed(string text)
    signal backspace()
    signal submit()
    columns: 3
    columnSpacing: root.theme.px(20); rowSpacing: root.theme.px(12)
    readonly property int size: root.theme.px(78)

    Repeater {
        model: ["1", "2", "3", "4", "5", "6", "7", "8", "9", "back", "0", "enter"]
        TouchButton {
            required property string modelData
            readonly property bool digit: modelData.length === 1
            width: root.size; height: root.size
            fill: modelData === "enter" ? Theme.active : digit ? Theme.surfaceHigh : "transparent"
            ink: modelData === "enter" ? Theme.onAccent : Theme.textPrimary
            glyph: modelData === "back" ? "󰁮" : modelData === "enter" ? "󰁔" : ""
            glyphSize: root.theme.fs(26)
            name: digit ? modelData : modelData === "back" ? "Backspace" : "Unlock"
            onPressedChanged: if (pressed) Haptics.play("key")
            onTapped: digit ? root.typed(modelData) : modelData === "back" ? root.backspace() : root.submit()
            Text {
                visible: parent.digit
                anchors.centerIn: parent
                text: parent.modelData; color: Theme.textPrimary
                font.family: Theme.fontUi; font.pixelSize: root.theme.fs(30)
            }
        }
    }
}
