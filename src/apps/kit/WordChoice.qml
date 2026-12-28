import QtQuick
import "../../"
import "../../mobile"

// A choice between a few short words, written as words: the chosen one in ink,
// the others quiet, a thin slanted line between them. For a choice inside a
// page; pages themselves are changed by a TabBar.
Row {
    id: root
    property var words: []              // { id, label }, and `name` where the label alone says too little
    property var at: ""                 // the chosen one's id
    property int size: 19
    property bool asks: false           // nothing is chosen yet and it matters: every word in ink
    signal chosen(var id)

    readonly property real _air: Phone.theme.px(root.size > 20 ? 10 : 8)
    Repeater {
        model: root.words
        Item {
            id: word
            required property var modelData
            required property int index
            readonly property bool on: word.modelData.id === root.at
            readonly property real before: word.index > 0 ? 2 * root._air + slash.width : 0
            width: before + label.width; height: Phone.theme.px(48)
            Accessible.role: Accessible.RadioButton; Accessible.name: word.modelData.name || word.modelData.label; Accessible.checked: word.on
            Accessible.onPressAction: root.chosen(word.modelData.id)
            Item {
                id: slash
                visible: word.index > 0
                x: root._air; width: Phone.theme.px(6); height: parent.height
                Rectangle { anchors.centerIn: parent; width: 1; height: Phone.theme.px(root.size * 0.95); rotation: 20; color: PhoneLook.outline; antialiasing: true }
            }
            Line {
                id: label
                x: word.before; anchors.verticalCenter: parent.verticalCenter
                text: word.modelData.label; size: root.size; weight: 500; wrapMode: Text.NoWrap
                color: word.on || root.asks ? PhoneLook.pageInk : PhoneLook.pageSecond
                Behavior on color { ColorAnimation { duration: Motion.effect(200) } }
            }
            // Half the way to the words beside it.
            MouseArea { x: word.before - root._air - (word.index > 0 ? slash.width / 2 : 0); width: parent.width - x + root._air + slash.width / 2; height: parent.height; onClicked: root.chosen(word.modelData.id) }
        }
    }
}
