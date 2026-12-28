import QtQuick
import "../"
import "gestures.js" as Gestures

// The home screen: the time, the apps that were put there, and a way into all
// the others. Up is the drawer, down is the shade, from anywhere on it.
Item {
    id: root

    readonly property ThemeSet theme: Phone.theme
    // The arrival: the content comes up a little as it fades in.
    property real shown: 1

    DragHandler {
        id: drag
        target: null
        xAxis.enabled: false
        grabPermissions: PointerHandler.CanTakeOverFromAnything
        property real speed: 0
        onActiveTranslationChanged: {
            if (!active) return
            speed = centroid.velocity.y / Phone.height
            const dy = activeTranslation.y
            if (dy < 0) { MobileState.dragDrawer(-dy / (Phone.height * MobileState.drawerReach)); MobileState.dragShade(0) }
            else { MobileState.dragShade(dy / (Phone.height * MobileState.shadeReach)); MobileState.dragDrawer(0) }
        }
        onActiveChanged: {
            if (active) return
            if (MobileState.shade > 0) MobileState.setShade(Gestures.panelRelease(MobileState.shade, speed, false), speed)
            else if (MobileState.drawer > 0) MobileState.setDrawer(Gestures.panelRelease(MobileState.drawer, -speed, false), -speed)
        }
    }

    Column {
        id: clock
        anchors { top: parent.top; topMargin: Phone.statusHeight + root.theme.px(56); left: parent.left; right: parent.right }
        spacing: root.theme.px(2)
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Time.clock(false, false)
            color: Theme.textPrimary
            font.family: Theme.fontUi; font.pixelSize: root.theme.fs(76); font.weight: Font.Medium
            font.features: { "tnum": 1 }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Time.format("dddd, d MMMM")
            color: Theme.textSecondary
            font.family: Theme.fontUi; font.pixelSize: root.theme.fs(17)
        }
    }

    Grid {
        id: grid
        anchors { bottom: search.top; bottomMargin: root.theme.px(20); left: parent.left; right: parent.right
                  leftMargin: root.theme.px(14); rightMargin: root.theme.px(14) }
        columns: 4
        rowSpacing: root.theme.px(10)
        Repeater {
            model: MobileApps.home
            AppTile { required property var modelData; entry: modelData; width: grid.width / 4 }
        }
    }

    TouchButton {
        id: search
        anchors { bottom: parent.bottom; bottomMargin: Phone.navHeight + root.theme.px(18); left: parent.left; right: parent.right
                  leftMargin: Phone.edge; rightMargin: Phone.edge }
        height: root.theme.px(52)
        fill: Theme.surfaceRaised
        glyph: "󰍉"; label: "Search apps"
        ink: Theme.textSecondary
        onTapped: { MobileState.setDrawer(true); MobileState.searchAsked() }
    }
}
