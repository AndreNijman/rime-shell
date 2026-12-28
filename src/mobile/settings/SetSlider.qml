import QtQuick
import "../"
import "../../"

// A value dragged from anywhere on its bar, under its name.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property string label: ""
    property string says: ""
    property alias value: bar.value
    property alias glyph: bar.glyph
    property alias floor: bar.floor
    signal moved(real value)
    signal glyphTapped()
    width: parent ? parent.width : 0
    height: col.implicitHeight + root.theme.px(20)
    opacity: root.enabled ? 1 : 0.4
    Column {
        id: col
        anchors { left: parent.left; right: parent.right; leftMargin: root.theme.px(18); rightMargin: root.theme.px(18); verticalCenter: parent.verticalCenter }
        spacing: root.theme.px(8)
        Item {
            width: parent.width; height: name.implicitHeight
            Text { id: name; text: root.label; color: Theme.textPrimary; font.family: PhoneLook.font; font.pixelSize: root.theme.fs(16) }
            Text { anchors.right: parent.right; text: root.says; color: Theme.textSecondary; font.family: Theme.fontMono; font.pixelSize: root.theme.fs(14) }
        }
        TouchSlider { id: bar; width: parent.width; name: root.label; onMoved: v => root.moved(v); onGlyphTapped: root.glyphTapped() }
    }
}
