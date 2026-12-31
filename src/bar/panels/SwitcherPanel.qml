import QtQuick
import Quickshell
import "../"
import "../../"
import "../../services"

// ALT+Tab's card. The list, the order, what a key does and whether games are
// left out are services/WindowSwitcherService.qml; this only shows it. It never
// has the keyboard (cards.js, `keys: false`): the compositor reports the keys
// and the release of ALT, and every other key still goes to the app.
BarPanel {
    id: root
    // The service empties its list the moment it closes; the card shows the
    // last one until it is gone.
    property var list: []
    property int index: 0
    readonly property bool up: WindowSwitcherService.open
    function _take() { if (root.up) { root.list = WindowSwitcherService.entries; root.index = WindowSwitcherService.index } }
    onUpChanged: root._take()
    Connections { target: WindowSwitcherService; function onIndexChanged() { root._take() } }
    Component.onCompleted: root._take()
    onOpened: root._take()
    onClosed: root.list = []

    readonly property real tileW: root.theme.px(110)
    readonly property real tileH: root.theme.px(112)
    readonly property real space: root.theme.px(8)
    readonly property int  cols: Math.max(1, Math.min(root.list.length, Math.floor((Screen.width - root.theme.px(128) + root.space) / (root.tileW + root.space))))
    readonly property int  rows: Math.ceil(root.list.length / root.cols)
    readonly property real rowW: root.cols * (root.tileW + root.space) - root.space
    panelWidth: Math.max(root.rowW, root.theme.px(300)) + 2 * root.pad.side

    readonly property var chosen: root.list[root.index] || null
    readonly property int col: root.index % root.cols
    readonly property int row: Math.floor(root.index / root.cols)

    // No part of it fades in one after the other: a first press shows its answer.
    Flickable {
        id: view
        width: root.contentWidth
        height: Math.min(contentHeight, root.maxHeight - root.pad.top - root.pad.bottom - root.gap - name.height)
        contentHeight: Math.max(1, root.rows) * (root.tileH + root.space) - root.space
        clip: contentHeight > height; interactive: false
        boundsBehavior: Flickable.StopAtBounds
        // The chosen one is never out of sight.
        contentY: { const y = root.row * (root.tileH + root.space); return Math.max(0, Math.min(contentHeight - height, y - (height - root.tileH) / 2)) }

        Item {
            x: Math.round((view.width - root.rowW) / 2)
            width: root.rowW; height: view.contentHeight

            // One marker that goes to the chosen window from the frame it is chosen.
            SpringFollower { id: mx; role: "selection"; live: root.shown && root.clock > 0.2; target: root.col * (root.tileW + root.space) }
            SpringFollower { id: my; role: "selection"; live: root.shown && root.clock > 0.2; target: root.row * (root.tileH + root.space) }
            Rectangle {
                objectName: "switcherMark"
                x: mx.value; y: my.value; width: root.tileW; height: root.tileH
                radius: root.theme.px(14); color: Theme.surfaceHigh
            }
            Repeater {
                model: root.list
                delegate: Item {
                    id: tile
                    required property var modelData
                    required property int index
                    readonly property bool current: tile.index === root.index
                    readonly property string appId: WindowSwitcherService.appIdFor(tile.modelData)
                    readonly property var entry: DesktopEntries.byId(tile.appId) || DesktopEntries.heuristicLookup(tile.appId)
                    x: tile.index % root.cols * (root.tileW + root.space); y: Math.floor(tile.index / root.cols) * (root.tileH + root.space)
                    width: root.tileW; height: root.tileH
                    Accessible.role: Accessible.ListItem
                    Accessible.name: WindowSwitcherService.labelFor(tile.modelData)
                    Accessible.selected: tile.current
                    Image {
                        id: face
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: root.theme.px(14)
                        width: root.theme.px(56); height: width; sourceSize: Qt.size(width * 2, height * 2)
                        fillMode: Image.PreserveAspectFit
                        source: IconService.forEntry(tile.entry)
                    }
                    BarIcon { anchors.centerIn: face; visible: face.status !== Image.Ready; name: "one"; size: root.theme.px(40); color: Theme.textSecondary }
                    BarText {
                        anchors { left: parent.left; right: parent.right; margins: root.theme.px(6); bottom: parent.bottom; bottomMargin: root.theme.px(10) }
                        k: root.k; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                        text: tile.entry && tile.entry.name ? tile.entry.name : tile.appId
                        color: tile.current ? Theme.textPrimary : Theme.textSecondary
                    }
                    // A click is a commit, as letting go of ALT is.
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.up) { WindowSwitcherService.index = tile.index; WindowSwitcherService.commit() }
                    }
                }
            }
        }
    }
    // The window's title in full: a tile has room for the app's name only.
    BarText {
        id: name
        objectName: "switcherTitle"
        width: root.contentWidth; k: root.k
        horizontalAlignment: Text.AlignHCenter; elide: Text.ElideMiddle
        text: WindowSwitcherService.labelFor(root.chosen)
        color: Theme.textSecondary; font.weight: Font.Normal
    }
}
