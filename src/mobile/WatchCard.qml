import QtQuick
import "../"
import "../services"

// The watch joined to this phone: whether it is here, what charge it has left,
// and a way to make it ring. The rest is in Settings, a tap away.
SheetRow {
    id: root
    readonly property bool here: WatchService.connected
    glyph: "󰖉"
    strong: root.here
    spare: find.width
    label: WatchService.name || "Watch"
    detail: !root.here ? "Not connected"
          : WatchService.battery < 0 ? "Connected"
          : "Connected, " + WatchService.battery + "%" + (WatchService.charging ? ", charging" : "")
    onTapped: MobileState.settingsAsked("devices")

    TouchButton {
        id: find
        anchors { right: parent.right; rightMargin: root.theme.px(4); verticalCenter: parent.verticalCenter }
        enabled: root.here
        label: WatchService.finding ? "Stop" : "Find"
        name: WatchService.finding ? "Stop ringing the watch" : "Ring the watch"
        fill: WatchService.finding ? Theme.active : Theme.surfaceHigh; ink: WatchService.finding ? Theme.onAccent : Theme.textPrimary
        onTapped: WatchService.find(!WatchService.finding)
    }
}
