import QtQuick
import "../../"
import "../../mobile"

// Rows that belong together, on one round card. It reaches out from the page's
// words to its edge. Each row draws the line above it (RowGround), so there is
// one between every two and none outside.
Item {
    id: root
    default property alias rows: column.data
    // Rows that come while a person looks: the others make room, or close up.
    property bool lively: false
    readonly property int around: Phone.theme.px(PhoneLook.tight)
    readonly property real reach: Phone.theme.px(PhoneLook.inset - PhoneLook.edge)
    implicitHeight: column.implicitHeight > 0 ? column.implicitHeight + 2 * root.around : 0
    Rectangle { x: -root.reach; width: parent.width + 2 * root.reach; height: parent.height; radius: Phone.theme.px(PhoneLook.corner.group); color: PhoneLook.pageRaised; visible: height > 0 }
    Behavior on implicitHeight { enabled: root.lively && !Motion.reduced; Soft { duration: Motion.softGap } }
    Column {
        id: column
        y: root.around; width: parent.width
        move: root.lively ? making : null
        add: root.lively ? coming : null
        Transition { id: making; Soft { property: "y"; duration: Motion.softGap } }
        Transition { id: coming; Soft { property: "opacity"; from: 0; to: 1 } }
    }
}
