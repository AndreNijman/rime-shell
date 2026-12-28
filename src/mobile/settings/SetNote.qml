import QtQuick
import "../"
import "../../"

// A sentence under or between settings.
Text {
    property bool wrong: false
    x: Phone.theme.px(18); width: (parent ? parent.width : 0) - 2 * x
    visible: text !== ""
    topPadding: Phone.theme.px(6); bottomPadding: Phone.theme.px(8)
    wrapMode: Text.Wrap; textFormat: Text.PlainText
    color: wrong ? Theme.danger : Theme.textSecondary
    font.family: PhoneLook.font; font.pixelSize: Phone.theme.fs(14); lineHeight: 1.15
}
