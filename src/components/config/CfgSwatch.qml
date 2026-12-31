import QtQuick
import "../../"

// A single palette chip with an optional caption underneath.
Column {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }   // P1-040: this output's sizes

    // Not a design colour — an unset-property sentinel. Every caller passes a
    // real colour; a visible black chip means someone forgot to. Do not "fix"
    // this to a token: a token would make the mistake invisible.
    property color swatchColor: "#000000"
    property string label: ""
    property int   size:   34
    // The new look's: a wide sample with its name under it, on the left.
    property bool  wide: SettingsLook.on
    spacing: root.wide ? theme.px(6) : 5

    // Not interactive, but the caption is the only thing that says which colour
    // this is, and a reader given an unnamed rectangle learns nothing.
    Accessible.role: Accessible.StaticText
    Accessible.name: root.label

    Rectangle {
        width:  root.wide ? root.width : root.size
        height: root.wide ? theme.px(36) : root.size
        radius: root.wide ? theme.px(9) : 9
        color:  root.swatchColor
        border.width: 1
        border.color: Qt.rgba(Theme.fixedLight.r, Theme.fixedLight.g, Theme.fixedLight.b, 0.15) // on a fixed surface
    }
    Text {
        visible: root.label !== ""
        width:   root.wide ? root.width : root.size
        horizontalAlignment: root.wide ? Text.AlignLeft : Text.AlignHCenter
        text:           root.label
        font.pixelSize: root.wide ? theme.fs(12) : theme.fs(8)
        color:          Theme.textSecondary
        elide:          Text.ElideRight
    }
}
