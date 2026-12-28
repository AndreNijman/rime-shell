import QtQuick
import "../kit"
import "../../mobile"

Line {
    size: 15; strong: true; quiet: true
    topPadding: Phone.theme.px(18); bottomPadding: Phone.theme.px(4); leftPadding: Phone.theme.px(4)
    Accessible.role: Accessible.Heading; Accessible.name: text
}
