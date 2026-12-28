import QtQuick
import "../"
import "../../"

// One of a few. `options` is [{ value, label }].
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property string label: ""
    property string detail: ""
    property var options: []
    property var value: null
    property int columns: root.options.length <= 3 ? root.options.length : 3
    signal chosen(var value)

    width: parent ? parent.width : 0
    height: col.implicitHeight + root.theme.px(20)
    opacity: root.enabled ? 1 : 0.4
    Column {
        id: col
        anchors { left: parent.left; right: parent.right; leftMargin: root.theme.px(18); rightMargin: root.theme.px(18); verticalCenter: parent.verticalCenter }
        spacing: root.theme.px(8)
        Text { width: parent.width; visible: root.label !== ""; text: root.label; color: Theme.textPrimary; font.family: PhoneLook.font; font.pixelSize: root.theme.fs(16) }
        Text { width: parent.width; visible: root.detail !== ""; wrapMode: Text.Wrap; text: root.detail; color: Theme.textSecondary
               font.family: PhoneLook.font; font.pixelSize: root.theme.fs(13) }
        Grid {
            id: grid
            width: parent.width; columns: Math.max(1, root.columns); spacing: root.theme.px(6)
            Repeater {
                model: root.options
                TouchButton {
                    id: option
                    required property var modelData
                    readonly property bool picked: modelData.value === root.value
                    width: (grid.width - grid.spacing * (grid.columns - 1)) / grid.columns
                    radius: root.theme.px(picked ? 24 : 14)
                    label: modelData.label; name: root.label + ": " + modelData.label
                    fill: picked ? Theme.active : Theme.surfaceHigh; ink: picked ? Theme.onAccent : Theme.textPrimary
                    Accessible.role: Accessible.RadioButton
                    Accessible.checked: option.picked
                    onTapped: root.chosen(modelData.value)
                }
            }
        }
    }
}
