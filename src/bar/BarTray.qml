import QtQuick
import Quickshell.Services.SystemTray
import "../"
import "state"

// Background apps: a chevron that opens the panel with all of them and their
// menus (panels/TrayPanel.qml). It is there while there are any.
BarButton {
    id: root
    objectName: "barTray"
    readonly property int count: SystemTray.items.values.length
    readonly property string screenName: root.parent && root.parent.screenName !== undefined ? root.parent.screenName : ""
    visible: root.count > 0
    open: Popups.barPanel === "tray"
    label: "Background apps, " + root.count + " running"
    tip: root.count === 1 ? "1 app running in the background" : root.count + " apps running in the background"
    onActivated: {
        const up = Popups.barPanel === "tray"
        Popups.closeAll()
        if (up) return
        BarState.asked = root.screenName
        Popups.barPanel = "tray"
    }
    BarIcon {
        name: "chevron"; color: root.ink; size: root.theme.px(16)
        rotation: root.open ? 180 : 0
        Behavior on rotation { enabled: !Motion.reduced; MotionFade { role: "state" } }
    }
}
