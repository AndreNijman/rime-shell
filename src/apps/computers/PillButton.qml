import QtQuick
import "../../"
import "../../mobile"

// A button with words on it. `strong` is the one thing the page is for.
TouchButton {
    property bool strong: false
    property bool danger: false
    fill: strong ? Theme.active : Theme.surfaceHigh
    ink: danger ? Theme.danger : strong ? Theme.onAccent : Theme.textPrimary
    height: Phone.theme.px(52)
}
