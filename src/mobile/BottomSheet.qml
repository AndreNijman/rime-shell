import QtQuick
import "../"
import "gestures.js" as Gestures

// The panel that comes up from the bottom edge for one short job.
// MobileState.sheet names which; it leaves by a
// tap outside it, a pull down, or the pill.
Item {
    id: root

    readonly property ThemeSet theme: Phone.theme
    property string showing: ""
    readonly property real at: Math.max(0, Math.min(1, move.value))
    visible: root.at > 0 || root.showing !== ""

    Connections {
        target: MobileState
        function onSheetChanged() {
            if (MobileState.sheet !== "") root.showing = MobileState.sheet
            const to = MobileState.sheet !== "" ? 1 : 0
            if (move.target !== to || root.at === 0) move.run(to)
        }
    }
    Glide { id: move; role: "release"; epsilon: 0.002; onSettled: if (move.value === 0) root.showing = "" }

    Rectangle { anchors.fill: parent; color: PhoneLook.veil; opacity: 0.35 * root.at
        MouseArea { anchors.fill: parent; onClicked: MobileState.closeSheet() } }

    readonly property real clear: Phone.navHeight + (OskService.open ? OskService.height : 0)
    readonly property real wide: Math.min(root.width, root.theme.px(600))
    readonly property real deep: Math.min(root.height * 0.8, (page.item ? page.item.implicitHeight : 0) + root.theme.px(24 + 16)) + root.clear
    // One solid piece, with what is on it, up from under the edge.
    Item {
        id: panel
        x: (root.width - width) / 2; width: root.wide; height: root.deep
        y: root.height - height * root.at
        Rectangle { anchors.fill: parent; color: PhoneLook.surface; topLeftRadius: root.theme.px(34); topRightRadius: topLeftRadius }
        MouseArea { anchors.fill: parent }      // nothing under it is touched
        DragHandler {
            id: pull
            target: null
            xAxis.enabled: false
            property real from: 1
            // Its own speeds: a TouchSpeed never hears of a touch that a row
            // or the panel took first.
            property var lately: []
            property real seen: 0
            // On the glass: the panel it is on moves with it.
            onCentroidChanged: {
                if (!active) return
                move.hold(Math.max(0.01, Math.min(1, from - (centroid.scenePosition.y - centroid.scenePressPosition.y) / root.deep)))
                lately = [...lately.slice(-2), centroid.velocity.y]
                seen = Date.now()
            }
            onActiveChanged: {
                if (active) { from = root.at; lately = []; seen = Date.now(); return }
                const speed = lately.length === 0 || Date.now() - seen > 90 ? 0 : -Gestures.middle(lately) / root.deep
                const open = Gestures.panelRelease(root.at, speed)
                move.run(open ? 1 : 0, speed)
                if (!open) MobileState.closeSheet()
            }
        }
        Loader {
            id: page
            onLoaded: if ("tones" in item) item.tones = Qt.binding(() => PhoneLook.panel)
            anchors { fill: parent; topMargin: root.theme.px(24); leftMargin: Phone.edge; rightMargin: Phone.edge
                      bottomMargin: root.clear + root.theme.px(16) }
            source: root.showing === "" ? "" : ({ "wifi": "WifiSheet.qml", "bluetooth": "BluetoothSheet.qml",
                                                  "power": "PowerSheet.qml", "app": "AppSheet.qml", "folder": "FolderSheet.qml" })[root.showing]
        }
    }
}
