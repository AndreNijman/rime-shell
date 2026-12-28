import QtQuick
import "../../"
import "../../mobile"

// The name of a page in large letters, clear of the way back above it.
Item {
    id: root
    property var page: null
    readonly property bool there: root.page !== null && root.page.large
    height: root.there ? words.y + words.height + Phone.theme.px(18) : root.page ? root.page.strip + Phone.theme.px(4) : 0
    Column {
        id: words
        visible: root.there
        x: Phone.theme.px(6); y: Phone.theme.px(root.page && root.page.backable ? 74 : 58)
        width: parent.width - 2 * x; spacing: Phone.theme.px(4)
        Line { width: parent.width; text: root.page ? root.page.title : ""; title: true; size: 31; lineHeight: 1.05; maximumLineCount: 3; elide: Text.ElideRight; Accessible.role: Accessible.Heading; Accessible.name: text }
        Line { width: parent.width; visible: text !== ""; text: root.page ? root.page.subtitle : ""; size: 15; quiet: true; elide: Text.ElideRight; wrapMode: Text.NoWrap }
    }
}
