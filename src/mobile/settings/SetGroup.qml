import QtQuick
import "../"
import "../../apps/kit"

// Settings that belong together, straight on the page, under a few words.
Column {
    id: root
    property string title: ""
    default property alias content: inner.data
    width: parent ? parent.width : 0

    Section { width: parent.width; visible: root.title !== ""; text: root.title }
    Item { width: 1; height: Phone.theme.px(26); visible: root.title === "" && root.y > 0 }
    Column { id: inner; width: parent.width }
}
