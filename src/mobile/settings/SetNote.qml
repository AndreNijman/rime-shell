import QtQuick
import "../"
import "../../"
import "../../apps/kit"

// A sentence under or between settings.
Line {
    property bool wrong: false
    width: parent ? parent.width : 0
    visible: text !== ""
    topPadding: Phone.theme.px(6); bottomPadding: Phone.theme.px(10)
    quiet: true; size: 14.5; lineHeight: 1.12
    color: wrong ? PhoneLook.appAccent : PhoneLook.pageSecond
}
