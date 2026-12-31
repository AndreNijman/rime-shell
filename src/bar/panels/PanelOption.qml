import QtQuick
import "../"
import "../../"

// A setting: its name, what it does, and a switch.
BarPart {
    id: root
    property string label: ""
    property string sub: ""
    property alias  checked: knob.checked
    property alias  interactive: knob.interactive
    signal toggled(bool value)
    implicitHeight: Math.max(root.theme.px(36), words.implicitHeight + root.theme.px(12))
    height: implicitHeight
    Column {
        id: words
        anchors { left: parent.left; leftMargin: root.theme.px(8); right: knob.left; rightMargin: root.theme.px(12); verticalCenter: parent.verticalCenter }
        BarText { width: parent.width; k: root.k; text: root.label; font.weight: Font.DemiBold; color: Theme.textPrimary; elide: Text.ElideRight }
        BarText { width: parent.width; k: root.k; visible: text !== ""; text: root.sub; wrapMode: Text.WordWrap; font.pixelSize: root.theme.fs(12); font.weight: Font.Normal; color: Theme.textSecondary }
    }
    PanelSwitch {
        id: knob
        anchors { right: parent.right; rightMargin: root.theme.px(6); verticalCenter: parent.verticalCenter }
        label: root.label
        Accessible.description: root.sub
        onToggled: v => root.toggled(v)
    }
}
