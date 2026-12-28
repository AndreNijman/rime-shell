import QtQuick
import "../"
import "../../"
import "../../apps/kit"

// The one number a page is about, and beside its foot what it is a number of.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property int value: 0
    property string of: ""
    property string detail: ""
    property bool low: false
    width: parent ? parent.width : 0; height: digits.height + root.theme.px(46)
    Accessible.role: Accessible.StaticText
    Accessible.name: root.value + " " + root.of + ", " + root.detail
    TallDigits {
        id: digits
        y: root.theme.px(24)
        text: String(root.value); height: root.theme.px(168); wide: root.theme.px(74); stroke: root.theme.px(16); gap: root.theme.px(12)
        ink: root.low ? PhoneLook.unread : PhoneLook.pageInk
    }
    Column {
        anchors { left: digits.right; leftMargin: root.theme.px(18); right: parent.right; bottom: digits.bottom }
        Line { width: parent.width; text: root.of; size: PhoneLook.text.button; weight: 650 }
        Line { width: parent.width; visible: text !== ""; text: root.detail; size: PhoneLook.text.plain; quiet: true }
    }
}
