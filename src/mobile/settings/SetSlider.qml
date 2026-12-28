import QtQuick
import "../"
import "../../"
import "../../apps/kit"

// A value dragged from anywhere on its bar, under its name.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property string label: ""
    property string says: ""
    property alias value: bar.value
    property alias sign: bar.sign
    property alias floor: bar.floor
    readonly property alias shown: bar.shown
    property bool lined: root.y > 0
    signal moved(real value)
    signal glyphTapped()
    width: parent ? parent.width : 0
    height: col.y + col.implicitHeight + root.theme.px(14)
    opacity: root.enabled ? 1 : 0.4
    Rectangle { visible: root.lined; width: parent.width; height: 1; color: PhoneLook.pageDivider }
    Column {
        id: col
        y: root.theme.px(17); width: parent.width
        spacing: root.theme.px(10)
        Item {
            width: parent.width; height: name.implicitHeight
            Line { id: name; text: root.label }
            Line { anchors.right: parent.right; text: root.says; size: PhoneLook.text.plain; quiet: true }
        }
        TouchSlider {
            id: bar
            width: parent.width; name: root.label; corner: root.theme.px(14)
            track: PhoneLook.pageHigh; fill: PhoneLook.appAccent; ink: PhoneLook.page
            onMoved: v => root.moved(v); onGlyphTapped: root.glyphTapped()
        }
    }
}
