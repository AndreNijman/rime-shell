import QtQuick
import "../"
import "../../"
import "../../apps/kit"

// Settings that belong together: one round card, and over it perhaps a few
// words. What is in it stands clear of the card's corners,
// `around` in from the
// page's own words.
Column {
    id: root
    property string title: ""
    property bool apart: root.y > 0     // something stands above it
    default property alias content: inner.data
    readonly property int around: Phone.theme.px(PhoneLook.pad + PhoneLook.edge - PhoneLook.inset)
    width: parent ? parent.width : 0

    Section { width: parent.width; visible: root.title !== ""; text: root.title; above: root.apart ? PhoneLook.section : 0 }
    Item { width: 1; height: Phone.theme.px(PhoneLook.gap); visible: root.title === "" && root.apart && inner.implicitHeight > 0 }
    Group {
        width: parent.width
        Column { id: inner; x: root.around; width: parent.width - 2 * x }
    }
}
