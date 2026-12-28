import QtQuick
import "../"

// Ten large digits, backspace and enter.
Grid {
    id: root
    readonly property ThemeSet theme: Phone.theme
    signal typed(string text)
    signal backspace()
    signal submit()
    property bool faint: false          // there is a wait; not for the moment a PIN is checked
    columns: 3
    readonly property int size: root.theme.px(86)
    columnSpacing: (root.theme.px(315) - 3 * root.size) / 2; rowSpacing: root.theme.px(13)

    Repeater {
        model: ["1", "2", "3", "4", "5", "6", "7", "8", "9", "back", "0", "enter"]
        TouchButton {
            id: key
            required property string modelData
            readonly property bool digit: modelData.length === 1
            width: root.size; height: root.size; opacity: root.faint ? 0.4 : 1
            fill: digit ? PhoneLook.surface : "transparent"
            name: digit ? modelData : modelData === "back" ? "Backspace" : "Unlock"
            onPressedChanged: if (pressed) Haptics.play("key")
            onTapped: digit ? root.typed(modelData) : modelData === "back" ? root.backspace() : root.submit()
            Text {
                visible: key.digit
                anchors.centerIn: parent
                text: key.modelData; color: PhoneLook.ink
                font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.page)
            }
            // White is what to press next.
            Rectangle {
                anchors.centerIn: parent
                visible: key.modelData === "enter"
                width: root.size; height: width; radius: width / 2; color: PhoneLook.lit
            }
            LineSign {
                visible: !key.digit
                anchors.centerIn: parent; width: root.theme.px(30); height: width
                name: key.modelData === "back" ? "erase" : "go"
                ink: key.modelData === "back" ? PhoneLook.overPicture : PhoneLook.litInk
            }
        }
    }
}
