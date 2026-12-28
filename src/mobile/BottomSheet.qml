import QtQuick
import "../"
import "gestures.js" as Gestures

// The panel that grows out of the bottom edge for one short job, as everything
// else grows out of the camera. MobileState.sheet names which; it leaves by a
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
            move.run(MobileState.sheet !== "" ? 1 : 0)
        }
    }
    Glide { id: move; role: "release"; epsilon: 0.002; onSettled: if (move.value === 0) root.showing = "" }

    Rectangle { anchors.fill: parent; color: PhoneLook.veil; opacity: 0.35 * root.at
        MouseArea { anchors.fill: parent; onClicked: MobileState.closeSheet() } }

    readonly property real clear: Phone.navHeight + (OskService.open ? OskService.height : 0)
    readonly property real wide: Math.min(root.width, root.theme.px(600))
    readonly property real deep: Math.min(root.height * 0.8, (page.item ? page.item.implicitHeight : 0) + root.theme.px(24 + 16)) + root.clear
    NotchShape {
        id: shape
        anchors.fill: parent
        low: true
        corner: root.theme.px(34)
        wide: root.theme.scale * Gestures.notchWidth(root.at, root.wide / root.theme.scale, 1.8)
        deep: Math.max(0, root.deep * root.at - pull.down)
    }
    Item {
        x: (root.width - width) / 2; y: root.height - height
        width: Math.max(1, shape.wide); height: Math.max(1, shape.deep)
        clip: root.at < 1 || pull.down > 0
        Item {
            x: (parent.width - width) / 2; width: root.wide; height: root.deep
            y: parent.height - height + pull.down
            opacity: Math.max(0, Math.min(1, 2.2 * (root.at - 0.22)))
            MouseArea { anchors.fill: parent }
            DragHandler {
                id: pull
                target: null
                xAxis.enabled: false
                property real down: 0
                onActiveTranslationChanged: if (active) down = Math.max(0, activeTranslation.y)
                onActiveChanged: if (!active) { if (down > root.theme.px(80)) MobileState.closeSheet(); down = 0 }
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
}
