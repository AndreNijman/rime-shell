import QtQuick
import "../"
import "../services"

// The time and the date, at the same place on home and on the lock: unlocking
// does not move them.
Column {
    id: root
    readonly property ThemeSet theme: Phone.theme
    anchors { top: parent.top; topMargin: Phone.statusHeight + root.theme.px(32); left: parent.left; leftMargin: root.theme.px(28) }
    spacing: root.theme.px(4)
    Text {
        text: Time.clock(false, false)
        color: Theme.textPrimary
        font.family: Theme.fontMono; font.pixelSize: root.theme.fs(78); font.weight: Font.Light
        font.letterSpacing: -root.theme.px(4); font.features: { "tnum": 1 }
    }
    Text {
        x: root.theme.px(4)
        text: Time.format("dddd, d MMMM")
        color: Theme.textPrimary
        font.family: Theme.fontUi; font.pixelSize: root.theme.fs(17); font.weight: Font.Medium
    }
}
