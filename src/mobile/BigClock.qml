import QtQuick
import "../"
import "../services"

// The time and the date, at the same place on home and on the lock: unlocking
// does not move them.
Column {
    id: root
    readonly property ThemeSet theme: Phone.theme
    anchors { top: parent.top; topMargin: root.theme.px(56); left: parent.left; leftMargin: root.theme.px(26) }
    Text {
        text: Time.clock(false, false)
        color: Theme.textPrimary
        font.family: "Noto Sans"; font.pixelSize: root.theme.fs(92); font.weight: Font.Light
        font.letterSpacing: -root.theme.fs(92) * 0.03; font.features: { "tnum": 1 }
        renderType: Text.CurveRendering     // the default is lumpy at this size
    }
    Text {
        x: root.theme.px(3)
        text: Time.format("dddd, d MMMM")
        color: Theme.textPrimary
        font.family: "Noto Sans"; font.pixelSize: root.theme.fs(18); font.weight: Font.Medium
    }
}
