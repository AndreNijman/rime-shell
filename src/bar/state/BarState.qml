pragma Singleton
import QtQuick
import Quickshell
import "../../"
import "../../services"
import "../plates.js" as Plates
import "../panels/right.js" as Right
import "../panels/left.js" as Left
import "../panels/centre.js" as Centre
import "../panels/cards.js" as Cards

// Which panel of the new top bar is open, and on which output. The open flags
// stay in Popups, where every shortcut, IPC call and button sets them; this
// only reads them. Loaded with the new bar and never with the classic one.
Singleton {
    id: root

    // The style in use, shaped as the person has it (Settings → Appearance → Shape).
    readonly property var style: Plates.style(SettingsService.barStyle, SettingsService.barShape)

    // Every panel there is: {kind, file, button, title}, by key.
    readonly property var panels: Object.assign({}, Right.PANELS, Left.PANELS, Centre.PANELS, Cards.PANELS)

    // What the flags ask for, whether or not the new bar has a panel for it.
    readonly property string wanted: WindowSwitcherService.open ? "switcher"
        : Popups.barPanel !== ""     ? Popups.barPanel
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
    readonly property string key: SettingsService.newBar && root.panels[root.wanted] && !root.aiming ? root.wanted : ""

    // A panel at the pointer (kind "point") first has to learn where that is. A
    // window is only told when the pointer enters it, so every output maps its
    // panel window (BarPanels) and the first that hears of it says so here. A
    // key opened it, and none does: the middle of the output in use.
    readonly property bool _points: SettingsService.newBar && root.panels[root.wanted] !== undefined && root.panels[root.wanted].kind === "point"
    property bool  _aimed: false
    readonly property bool aiming: root._points && !root._aimed
    property point pointer: Qt.point(0, 0)
    property bool  centred: false
    on_PointsChanged: { root._aimed = false; if (root._points) lost.restart(); else lost.stop() }
    function aim(screenName, x, y) {
        if (!root.aiming) return
        lost.stop()
        root.pointer = Qt.point(x, y)
        root.centred = x < 0
        if (screenName !== "") root.asked = screenName
        root._aimed = true
    }
    Timer { id: lost; interval: 120; onTriggered: root.aim("", -1, -1) }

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
