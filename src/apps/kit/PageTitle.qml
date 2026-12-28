import QtQuick
import "../../"
import "../../mobile"

// The name of a page in large letters, clear of the way back above it.
Item {
    id: root
    property var page: null
    readonly property bool there: root.page !== null && root.page.large && root.page.bleed <= 0
    height: root.there ? words.y + words.height + Phone.theme.px(8) : root.page && root.page.bleed <= 0 ? root.page.strip + Phone.theme.px(4) : 0
    Column {
        id: words
        visible: root.there
        y: Phone.theme.px(root.page && root.page.backable ? 68 : 44)
        width: parent.width; spacing: Phone.theme.px(4)
        Line { width: parent.width; text: root.page ? root.page.title : ""; title: true; size: PhoneLook.text.page; lineHeight: 1.05; maximumLineCount: 3; elide: Text.ElideRight; Accessible.role: Accessible.Heading; Accessible.name: text }
        Line { width: parent.width; visible: text !== ""; text: root.page ? root.page.subtitle : ""; size: PhoneLook.text.plain; quiet: true; elide: Text.ElideRight; wrapMode: Text.NoWrap }
    }
}
