import QtQuick
import "../../"
import "../../mobile"

// The words over rows that belong together, much nearer to them than to what
// is above, and perhaps one thing to do with all of them.
Item {
    id: root
    property alias text: words.text
    property alias action: act.label
    property real above: 34
    signal tapped()
    implicitHeight: words.y + words.height + Phone.theme.px(4)
    Line { id: words; y: Phone.theme.px(root.above); width: parent.width - (act.visible ? act.width + Phone.theme.px(12) : 0); size: PhoneLook.text.strong; weight: 700; maximumLineCount: 2; elide: Text.ElideRight
           Accessible.role: Accessible.Heading; Accessible.name: text }
    PillButton { id: act; visible: label !== ""; plain: true; anchors { right: parent.right; verticalCenter: words.verticalCenter } onTapped: root.tapped() }
}
