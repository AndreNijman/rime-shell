import QtQuick
import "../"
import "../../"
import "../../apps/kit"

// A sentence under or between settings.
Line {
    property bool wrong: false
    width: parent ? parent.width : 0
    visible: text !== ""
    topPadding: Phone.theme.px(y > 0 ? PhoneLook.tight : 14); bottomPadding: Phone.theme.px(14)
    size: PhoneLook.text.small; lineHeight: 1.12
    quiet: !wrong
}
