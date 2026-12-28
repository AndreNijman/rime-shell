import QtQuick
import "../kit"
import "../../"
import "../../mobile"

// Many apps, one long Group: only the rows on the screen are made.
ListView {
    id: root
    signal picked(var app)
    readonly property real above: headerItem ? headerItem.height : 0
    readonly property real below: footerItem ? footerItem.height : 0
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    Rectangle {
        parent: root.contentItem; z: -1
        width: root.width; y: root.originY + (root.verticalLayoutDirection === ListView.BottomToTop ? 0 : root.above)
        height: root.contentHeight - root.above - root.below; visible: root.count > 0
        radius: Phone.theme.px(26); color: PhoneLook.group
    }
    delegate: AppRow {
        required property var modelData
        required property int index
        readonly property bool upward: root.verticalLayoutDirection === ListView.BottomToTop
        width: root.width; app: modelData
        first: index === (upward ? root.count - 1 : 0); last: index === (upward ? 0 : root.count - 1)
        onTapped: root.picked(modelData)
    }
}
