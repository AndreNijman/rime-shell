pragma Singleton
import QtQuick
import Quickshell
import "../../"
import "../../services"
import "../panels/right.js" as Right
import "../panels/left.js" as Left
import "../panels/centre.js" as Centre
import "../panels/cards.js" as Cards

// Which panel of the new top bar is open, and on which output. The open flags
// stay in Popups, where every shortcut, IPC call and button sets them; this
// only reads them. Loaded with the new bar and never with the classic one.
Singleton {
    id: root

    // Every panel there is: {kind, file, button, title}, by key.
    readonly property var panels: Object.assign({}, Right.PANELS, Left.PANELS, Centre.PANELS, Cards.PANELS)

    // What the flags ask for, whether or not the new bar has a panel for it.
    readonly property string wanted: Popups.barPanel !== ""     ? Popups.barPanel
        : Popups.quickOpen         ? "quick"
        : Popups.networkOpen       ? (Popups.networkPage || "wifi")
        : Popups.audioOpen         ? "sound"
        : Popups.batteryOpen       ? "battery"
        : Popups.notificationsOpen ? "notifications"
        : Popups.archMenuOpen      ? "menu"
        : Popups.dashboardOpen     ? "dashboard"
        : Popups.wallpaperOpen     ? "wallpaper"
        : Popups.clipboardOpen     ? "clipboard"
        : Popups.overviewOpen      ? "overview"
        : Popups.contextMenuOpen   ? "desktop"
        : Popups.cheatSheetOpen    ? "shortcuts" : ""
    readonly property string key: SettingsService.newBar && root.panels[root.wanted] ? root.wanted : ""

    // The output it is on: the one whose icon was pressed, the one the caller
    // named, or the one in use.
    property string asked: ""
    property string screen: ""
    onKeyChanged: {
        if (root.key === "") return
        const named = root.key === "dashboard" ? Popups.dashboardScreen
                    : root.key === "overview" ? Popups.overviewScreen
                    : root.key === "shortcuts" ? Popups.cheatSheetScreen : ""
        const names = Quickshell.screens.map(s => s.name)
        const first = [root.asked, named, CompositorService.focusedOutput].find(n => names.includes(n))
        root.screen = first || names[0] || ""
        root.asked = ""
    }

    // Setting up a recording (ShellState.screenRecord: a shortcut, IPC, a tile)
    // is the panel "record", once there is one; closed again it is called off.
    readonly property bool _recording: SettingsService.newBar && root.panels.record !== undefined && ShellState.screenRecord && !ScreenRecService.recording
    on_RecordingChanged: {
        if (root._recording) { Popups.closeAll(); Popups.barPanel = "record" }
        else if (Popups.barPanel === "record" && ScreenRecService.recording) Popups.barPanel = ""
    }
    onWantedChanged: if (root._recording && root.wanted !== "record") ScreenRecService.cancelSetup()

    // The popups that have a panel here are not shown a second time (PopupLayer).
    Binding { target: Popups; property: "barPanels"; value: SettingsService.newBar ? root.panels : ({}) }
    Connections {
        target: SettingsService
        function onNewBarChanged() { Popups.closeAll() }
    }
}
