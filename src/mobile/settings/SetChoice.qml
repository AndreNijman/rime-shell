import QtQuick
import "../"
import "../../"
import "../../apps/kit"

// One of a few, in one block: what is chosen slides to where the finger was.
// `options` is [{ value, label }]. Under a heading that asks already, `name` is
// for a screen reader and `label` stays empty.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property string label: ""
    property string name: root.label
    property string detail: ""
    property var options: []
    property var value: null
    property int columns: root.options.length <= 3 ? root.options.length : 3
    property bool lined: root.y > 0 && root.label !== ""
    signal chosen(var value)

    width: parent ? parent.width : 0
    height: col.y + col.implicitHeight + root.theme.px(14)
    opacity: root.enabled ? 1 : 0.4
    Rectangle { visible: root.lined; width: parent.width; height: 1; color: PhoneLook.pageDivider }
    Column {
        id: col
        y: root.theme.px(root.label !== "" ? 17 : 10)
        width: parent.width
        spacing: root.theme.px(10)
        Column {
            width: parent.width; visible: root.label !== "" || root.detail !== ""
            Line { width: parent.width; visible: root.label !== ""; text: root.label }
            Line { width: parent.width; visible: root.detail !== ""; text: root.detail; size: PhoneLook.text.detail; quiet: true }
        }
        Rectangle {
            id: block
            readonly property int cell: root.theme.px(44)
            readonly property int pad: root.theme.px(4)
            readonly property int at: root.options.findIndex(o => o.value === root.value)
            readonly property real step: (width - 2 * pad) / Math.max(1, root.columns)
            width: parent.width; height: Math.ceil(root.options.length / Math.max(1, root.columns)) * cell + 2 * pad
            radius: root.theme.px(PhoneLook.corner.control); color: PhoneLook.pageRaised
            Rectangle {
                id: picked
                visible: block.at >= 0
                x: block.pad + (Math.max(0, block.at) % root.columns) * block.step; y: block.pad + Math.floor(Math.max(0, block.at) / root.columns) * block.cell
                width: block.step; height: block.cell; radius: root.theme.px(PhoneLook.corner.inner); color: PhoneLook.pageButton
                // Not on its way in: only a choice moves it.
                Behavior on x { enabled: root.settled; NumberAnimation { duration: Motion.state; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel } }
                Behavior on y { enabled: root.settled; NumberAnimation { duration: Motion.state; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel } }
            }
            Repeater {
                model: root.options
                Item {
                    id: option
                    required property var modelData
                    required property int index
                    readonly property string label: modelData.label
                    readonly property bool picked: index === block.at
                    x: block.pad + (index % root.columns) * block.step; y: block.pad + Math.floor(index / root.columns) * block.cell
                    width: block.step; height: block.cell
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: root.name + ": " + option.label
                    Accessible.checked: option.picked
                    Accessible.onPressAction: root.chosen(option.modelData.value)
                    Line {
                        anchors { fill: parent; leftMargin: root.theme.px(6); rightMargin: root.theme.px(6) }
                        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                        fontSizeMode: Text.HorizontalFit; minimumPixelSize: Phone.theme.fs(12)
                        text: option.label; size: 15; weight: 600; wrapMode: Text.NoWrap; elide: Text.ElideRight
                        color: option.picked ? PhoneLook.pageButtonInk : PhoneLook.pageSecond
                        opacity: area.pressed ? 0.6 : 1
                    }
                    MouseArea { id: area; anchors.fill: parent; onClicked: { root.settled = true; root.chosen(option.modelData.value) } }
                }
            }
        }
    }
    property bool settled: false
}
