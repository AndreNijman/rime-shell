import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Notifications
import "../"
import "../services"

// A notification arriving: a card under the status bar for a few seconds. The
// window exists only while there is one.
PanelWindow {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property var notification: null
    screen: Phone.screen
    visible: root.notification !== null && !LockState.locked && !MobileState.shadeOpen
    anchors.top: true
    margins.top: Phone.statusHeight
    exclusionMode: ExclusionMode.Ignore
    implicitWidth: Phone.width - 2 * root.theme.px(12); implicitHeight: Math.max(1, card.item ? card.item.height : 1)
    color: "transparent"
    WlrLayershell.namespace: "rime-mobile-toast"
    WlrLayershell.layer: WlrLayer.Overlay

    Connections {
        target: NotificationService
        function onNotificationAdded(n) {
            // An alarm has a card of its own (AlarmScreen.qml).
            if (ClockService.available && n.urgency === NotificationUrgency.Critical && n.hints["x-rime-key"] === "rime-clock") return
            root.notification = n; bye.restart()
        }
        function onListChanged() { if (root.notification && NotificationService.list.indexOf(root.notification) < 0) root.notification = null }
    }
    Timer { id: bye; interval: root.notification && root.notification.urgency === NotificationUrgency.Critical ? 15000 : 5000
            onTriggered: root.notification = null }
    Loader {
        id: card
        width: parent.width
        active: root.notification !== null
        sourceComponent: NotificationCard { notes: [root.notification]; name: MobileNotes.nameFor(root.notification); open: false; width: card.width; onGone: root.notification = null }
    }
    // Pushed up, it goes; it is still in the shade.
    DragHandler {
        target: null; xAxis.enabled: false
        onActiveTranslationChanged: if (active && activeTranslation.y < -root.theme.px(16)) root.notification = null
    }
}
