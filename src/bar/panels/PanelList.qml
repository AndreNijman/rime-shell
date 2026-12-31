import QtQuick
import "../"
import "../../"

// Lines under each other, no taller than `most`; a longer list scrolls, and
// follows the keyboard. When one grows, comes or goes, the others slide.
Flickable {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    property real most: 10000
    property alias spacing: column.spacing
    default property alias lines: column.data

    height: Math.min(column.implicitHeight, Math.max(root.theme.px(96), root.most))
    contentWidth: width; contentHeight: column.implicitHeight
    boundsBehavior: Flickable.StopAtBounds
    interactive: contentHeight > height + 1
    clip: root.interactive

    Column {
        id: column
        width: root.width
        spacing: root.theme.px(4)
        move: Transition {
            NumberAnimation { property: "y"; duration: Motion.page; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.standardDecel }
        }
    }
    Connections {
        target: root.Window.window
        enabled: root.interactive
        function onActiveFocusItemChanged() {
            const it = root.Window.window ? root.Window.window.activeFocusItem : null
            let p = it
            while (p && p !== column) p = p.parent
            if (!p) return
            const y = it.mapToItem(column, 0, 0).y, edge = root.theme.px(8)
            if (y - edge < root.contentY) root.contentY = Math.max(0, y - edge)
            else if (y + it.height + edge > root.contentY + root.height) root.contentY = Math.min(root.contentHeight - root.height, y + it.height + edge - root.height)
        }
    }
    Rectangle {
        parent: root
        visible: root.interactive
        anchors.right: parent.right
        width: root.theme.px(3); radius: width / 2
        y: root.visibleArea.yPosition * root.height
        height: Math.max(root.theme.px(20), root.visibleArea.heightRatio * root.height)
        color: Theme.outlineStrong
    }
}
