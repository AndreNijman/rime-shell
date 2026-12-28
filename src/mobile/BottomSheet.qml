import QtQuick
import "../"

// The panel that rises from the bottom for one short job. MobileState.sheet
// names which; it leaves by a tap outside it, a pull down, or the pill.
Item {
    id: root

    readonly property ThemeSet theme: Phone.theme
    property string showing: ""
    property real at: 0
    visible: root.at > 0

    Connections {
        target: MobileState
        function onSheetChanged() {
            if (MobileState.sheet !== "") root.showing = MobileState.sheet
            move.to = MobileState.sheet !== "" ? 1 : 0
            move.restart()
        }
    }
    NumberAnimation {
        id: move
        target: root; property: "at"; duration: Motion.surfaceEnterSmall
        easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel
        onFinished: if (root.at === 0) root.showing = ""
    }

    Rectangle { anchors.fill: parent; color: Theme.background; opacity: 0.6 * root.at
        MouseArea { anchors.fill: parent; onClicked: MobileState.closeSheet() } }

    Rectangle {
        id: panel
        readonly property real clear: Phone.navHeight + (OskService.open ? OskService.height : 0)
        width: parent.width
        height: Math.min(parent.height * 0.8, (page.item ? page.item.implicitHeight : 0) + root.theme.px(44)) + clear + radius
        y: parent.height - (height - radius) * root.at + pull.down
        radius: root.theme.px(28)
        color: Theme.surfaceBase
        MouseArea { anchors.fill: parent }
        DragHandler {
            id: pull
            target: null
            xAxis.enabled: false
            property real down: 0
            onActiveTranslationChanged: if (active) down = Math.max(0, activeTranslation.y)
            onActiveChanged: if (!active) { if (down > root.theme.px(80)) MobileState.closeSheet(); down = 0 }
        }
        Rectangle {
            anchors { top: parent.top; topMargin: root.theme.px(10); horizontalCenter: parent.horizontalCenter }
            width: root.theme.px(36); height: root.theme.px(4); radius: height / 2; color: Theme.outlineStrong
        }
        Loader {
            id: page
            anchors { fill: parent; topMargin: root.theme.px(28); leftMargin: Phone.edge; rightMargin: Phone.edge
                      bottomMargin: panel.clear + panel.radius + root.theme.px(16) }
            source: root.showing === "" ? "" : ({ "wifi": "WifiSheet.qml", "bluetooth": "BluetoothSheet.qml",
                                                  "power": "PowerSheet.qml", "app": "AppSheet.qml", "folder": "FolderSheet.qml" })[root.showing]
        }
    }
}
