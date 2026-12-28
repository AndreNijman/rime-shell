import QtQuick
import "../../"
import "../../mobile"

// The words over rows that belong together, much nearer to them than to what
// is above, and perhaps one thing to do with all of them.
Item {
    id: root
    property alias text: words.text
    property alias action: act.label
    property real above: PhoneLook.section
    signal tapped()
    implicitHeight: words.y + words.height + Phone.theme.px(12)
    Line { id: words; y: Phone.theme.px(root.above); width: parent.width - (act.visible ? act.width + Phone.theme.px(PhoneLook.gap) : 0); size: PhoneLook.text.heading; maximumLineCount: 2; elide: Text.ElideRight
           Accessible.role: Accessible.Heading; Accessible.name: text }
    PillButton { id: act; visible: label !== ""; small: true; outlined: true; anchors { right: parent.right; rightMargin: -Phone.theme.px(PhoneLook.inset - PhoneLook.edge); verticalCenter: words.verticalCenter } onTapped: root.tapped() }
}
