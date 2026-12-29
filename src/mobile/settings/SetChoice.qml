import QtQuick
import "../"
import "../../"
import "../../apps/kit"

// One of a few: plain words in a line, with the chosen one lit, or round
// buttons where they are too many for one. `options` is [{ value, label }].
// Under a heading that asks already, `name` is for a screen reader and `label`
// stays empty.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property string label: ""
    property string name: root.label
    property string detail: ""
    property var options: []
    property var value: null
    property bool lined: root.y > 0 && root.label !== ""
    signal chosen(var value)

    readonly property real _slash: root.theme.px(32)
    readonly property bool _words: root.options.length <= 4
        && root.options.reduce((sum, o) => sum + Math.ceil(ruler.advanceWidth(o.label)), root._slash * (root.options.length - 1)) <= root.width
    FontMetrics { id: ruler; font { family: PhoneLook.font; pixelSize: root.theme.fs(19); weight: 500 } }

    width: parent ? parent.width : 0
    height: col.y + col.implicitHeight + root.theme.px(root._words ? PhoneLook.tight : 14)
    opacity: root.enabled ? 1 : 0.4
    SetGround { lined: root.lined }
    Column {
        id: col
        y: root.theme.px(head.visible ? 14 : root._words ? PhoneLook.tight : 14)
        width: parent.width
        spacing: root.theme.px(root._words ? 0 : PhoneLook.gap)
        Column {
            id: head
            width: parent.width; visible: root.label !== "" || root.detail !== ""
            Line { width: parent.width; visible: root.label !== ""; text: root.label }
            Line { width: parent.width; visible: root.detail !== ""; text: root.detail; size: PhoneLook.text.small; quiet: true }
        }
        Flow {
            width: parent.width
            spacing: root._words ? 0 : root.theme.px(8)
            Repeater {
                model: root.options
                Item {
                    id: option
                    required property var modelData
                    required property int index
                    readonly property string label: modelData.label
                    readonly property bool picked: modelData.value === root.value
                    readonly property real before: root._words && index > 0 ? root._slash : 0
                    width: before + word.width; height: root.theme.px(root._words ? 48 : 44)
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: root.name + ": " + option.label
                    Accessible.checked: option.picked
                    Accessible.onPressAction: root.chosen(option.modelData.value)
                    // Between two words, leaning as the cut in Rime's signs does.
                    Rectangle {
                        visible: option.before > 0; x: (option.before - width) / 2; anchors.verticalCenter: parent.verticalCenter
                        width: root.theme.px(1.5); height: root.theme.px(19); rotation: 18; antialiasing: true; color: PhoneLook.outline
                    }
                    Rectangle {
                        visible: !root._words
                        anchors.fill: parent; radius: height / 2; color: option.picked ? PhoneLook.pageButton : PhoneLook.pageHigh
                        Behavior on color { ColorAnimation { duration: Motion.softSwitch } }
                    }
                    Line {
                        id: word
                        x: option.before; anchors.verticalCenter: parent.verticalCenter
                        width: Math.ceil(implicitWidth); leftPadding: root._words ? 0 : root.theme.px(18); rightPadding: leftPadding
                        text: option.label; size: root._words ? 19 : PhoneLook.text.small; weight: 500; wrapMode: Text.NoWrap
                        color: !option.picked ? root._words ? PhoneLook.pageSecond : PhoneLook.pageInk : root._words ? PhoneLook.pageInk : PhoneLook.pageButtonInk
                        opacity: area.pressed ? 0.6 : 1
                        Behavior on color { ColorAnimation { duration: Motion.softSwitch } }
                    }
                    MouseArea { id: area; anchors.fill: parent; onClicked: root.chosen(option.modelData.value) }
                }
            }
        }
    }
}
