import QtQuick
import "../"
import "../../"

// Settings that belong together, on one card.
Column {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property string title: ""
    default property alias content: inner.data
    width: parent ? parent.width : 0
    topPadding: root.theme.px(6); bottomPadding: root.theme.px(10)

    Text {
        x: Phone.edge; visible: root.title !== ""
        topPadding: root.theme.px(8); bottomPadding: root.theme.px(8)
        text: root.title; color: Theme.textSecondary
        font.family: PhoneLook.font; font.pixelSize: root.theme.fs(14); font.weight: Font.DemiBold
    }
    Rectangle {
        x: root.theme.px(12); width: root.width - 2 * x
        height: inner.implicitHeight + root.theme.px(12)
        radius: root.theme.px(24); color: Theme.surfaceRaised
        Column { id: inner; y: root.theme.px(6); width: parent.width }
    }
}
