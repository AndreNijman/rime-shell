import QtQuick
import "../../"
import "../../mobile"
import "../kit"

// Words to choose from, in a row, a thin slanted line between each two. The
// chosen one is in ink. `options` is [{ value, name }].
Row {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property var options: []
    property var value
    property real size: PhoneLook.text.row
    property real apart: root.theme.px(PhoneLook.gap)
    signal chosen(var value)
    height: Phone.touch
    Repeater {
        model: root.options
        Row {
            id: one
            required property int index
            required property var modelData
            readonly property bool on: one.modelData.value === root.value
            height: root.height
            Item {
                visible: one.index > 0; width: 2 * root.apart + 1; height: parent.height
                Rectangle { anchors.centerIn: parent; width: 1; height: root.theme.px(18); rotation: 18; color: PhoneLook.outline; antialiasing: true }
            }
            Line {
                id: word
                anchors.verticalCenter: parent.verticalCenter
                text: one.modelData.name; size: root.size; quiet: !one.on; weight: one.on ? 600 : 500; wrapMode: Text.NoWrap
                Behavior on color { ColorAnimation { duration: Motion.softSwitch } }
                Accessible.role: Accessible.RadioButton; Accessible.name: text; Accessible.checked: one.on
                Accessible.onPressAction: root.chosen(one.modelData.value)
                MouseArea { x: -root.apart; width: parent.width + 2 * root.apart; height: root.height; anchors.verticalCenter: parent.verticalCenter; onClicked: root.chosen(one.modelData.value) }
            }
        }
    }
}
