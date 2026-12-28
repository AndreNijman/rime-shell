import QtQuick
import "../../"
import "../../mobile"

// Words. PlainText always: much of what is shown was written by an agent or
// another computer.
Text {
    property int size: 15
    property bool strong: false
    property bool mono: false
    property bool quiet: false
    textFormat: Text.PlainText
    wrapMode: Text.Wrap
    color: quiet ? Theme.textSecondary : Theme.textPrimary
    font.family: mono ? Theme.fontMono : Theme.fontUi
    font.pixelSize: Phone.theme.fs(size)
    font.weight: strong ? Font.DemiBold : Font.Normal
}
