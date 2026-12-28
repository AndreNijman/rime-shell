import QtQuick
import "../../"
import "../../mobile"

// Words. PlainText always: much of what is shown was written by an agent or
// another computer. `on` is the `inks` of the coloured block it stands on.
Text {
    property real size: PhoneLook.text.row
    property int weight: strong || title || size >= PhoneLook.text.heading ? 600 : quiet || mono ? 400 : 500
    property bool strong: false
    property bool mono: false
    property bool quiet: false
    property bool title: false
    property var on: null
    textFormat: Text.PlainText
    wrapMode: Text.Wrap
    color: quiet ? (on ? on.second : PhoneLook.pageSecond) : on ? on.ink : PhoneLook.pageInk
    font.family: mono ? Theme.fontMono : PhoneLook.font
    font.pixelSize: Phone.theme.fs(size)
    font.weight: weight
    font.letterSpacing: !mono && size >= PhoneLook.text.heading ? -0.02 * Phone.theme.fs(size) : 0
}
