import QtQuick
import "../../"
import "../../mobile"

// Words. PlainText always: much of what is shown was written by an agent or
// another computer. `title` is the face of the names of pages.
Text {
    property real size: 16.5
    property int weight: strong || title ? 600 : quiet || mono ? 450 : 550
    property bool strong: false
    property bool mono: false
    property bool quiet: false
    property bool title: false
    textFormat: Text.PlainText
    wrapMode: Text.Wrap
    color: quiet ? PhoneLook.pageSecond : PhoneLook.pageInk
    font.family: mono ? Theme.fontMono : title ? PhoneLook.titleFont : PhoneLook.font
    font.pixelSize: Phone.theme.fs(size)
    font.weight: weight
    font.letterSpacing: title ? -0.02 * Phone.theme.fs(size) : 0
}
