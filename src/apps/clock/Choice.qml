import QtQuick
import "../../"
import "../../mobile"

// Two to four short choices as plain words with a slanted line between them; the chosen one is in ink.
Row {
    id: root
    property var words: []
    property int at: 0
    signal chosen(int index)
    Repeater {
        model: root.words
        Row {
            id: one
            required property string modelData
            required property int index
            Item {
                visible: one.index > 0
                width: Phone.theme.px(27); height: Phone.theme.px(48)
                Rectangle { anchors.centerIn: parent; width: Math.max(1, Phone.theme.px(1)); height: Phone.theme.px(19); rotation: 18; antialiasing: true; color: Look.outline }
            }
            Item {
                width: word.width; height: Phone.theme.px(48)
                Accessible.role: Accessible.RadioButton
                Accessible.name: one.modelData + (root.at === one.index ? ", chosen" : "")
                Accessible.checked: root.at === one.index
                Accessible.onPressAction: root.chosen(one.index)
                Words {
                    id: word
                    anchors.verticalCenter: parent.verticalCenter
                    text: one.modelData; size: 23; font.weight: Font.Medium; font.letterSpacing: -0.01 * Phone.theme.fs(size)
                    color: root.at === one.index ? Look.ink : Qt.alpha(Look.second, 0.75)
                    Behavior on color { enabled: !Motion.reduced; ColorAnimation { duration: 200 } }
                }
                MouseArea { anchors.fill: parent; anchors.margins: -Phone.theme.px(6); onClicked: root.chosen(one.index) }
            }
        }
    }
}
