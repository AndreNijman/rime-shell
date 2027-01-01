pragma Singleton
import QtQuick
import "../"

QtObject {
    // ── Per-popup open state ───────────────────────────────────────────────────
    property bool audioOpen:         false
    property bool networkOpen:       false
    property bool notificationsOpen: false
    // The battery pane (popups/BatteryPane.qml), out of the right notch.
    property bool batteryOpen:       false
    property bool archMenuOpen:      false
    property bool dashboardOpen:     false
    property string dashboardScreen: ""
    property bool wallpaperOpen:     false
    property bool notificationToastOpen:    false
    property bool quickOpen: false
    // A panel only the new top bar has (src/bar/panels/), by its key.
    property string barPanel: ""
    // The panels the new top bar shows itself, by key; empty with the classic
    // bar. PopupLayer leaves those out.
    property var barPanels: ({})
    // How far down what hangs from the new bar's middle reaches: a message, a
    // sheet. The level's capsule goes below it (Osd.qml).
    property real barMessage: 0
    property real barSheet:   0
    readonly property real barReach: Math.max(barMessage, barSheet)
    property bool clipboardOpen:     false
    // Desktop right-click menu. Replaces the compositor's own root menu; see
    // popups/ContextMenu.qml.
    property bool contextMenuOpen:   false
    // The workspace overview (SUPER+Tab): every workspace of the focused one's
    // group of ten, its windows live, out of the centre notch. popups/Overview.qml.
    property bool overviewOpen:      false
    property string overviewScreen:  ""
    // The keyboard shortcut sheet (windows/CheatSheet.qml), SUPER+/. It takes
    // the keyboard, like the Nexus and the notepad, so closeAll() (which a
    // compositor focus change calls) leaves it alone; Escape and a click
    // outside close it.
    property bool cheatSheetOpen:    false
    property string cheatSheetScreen: ""
    property bool cheatSheetMapped:  false   // still on screen while it leaves

    // ── Notification reply ───────────────────────────────────────────────────
    // The id of the notification whose card the centre opens in reply mode, or
    // null. The toast sets it: its surface takes no keyboard (RightPanel), so a
    // reply is typed in the centre. closeAll() clears it, so every later open
    // of the centre is a plain one.
    property var notificationReplyId: null
    function replyToNotification(id) {
        closeAll()
        notificationsOpen   = true
        notificationReplyId = id
    }

    // ── Dashboard — per-page state ───────────────────────────────────────────
    property int    dashboardPageWidth: 900
    property string dashboardPage:      "home"
    
    // ── Audio popup — per-page state ─────────────────────────────────────────
    property string audioPage: "output"

    // ── Network popup — per-page content (string key) ─────────────────────────
    property string networkPage: "wifi"

    // ── Universal popup behavior settings ─────────────────────────────────────
    property int  slideDuration:   Theme.animDuration

    // ── Confirm dialog ────────────────────────────────────────────────────────
    property bool   confirmOpen:    false
    property string confirmTitle:   ""
    property string confirmMessage: ""
    property string confirmLabel:   "Confirm"
    property string confirmAction:  ""
    property string confirmGfxMode: ""
    property bool   confirmRunning: false

    function showConfirm(title, message, label, action, gfxMode) {
        confirmTitle   = title
        confirmMessage = message
        confirmLabel   = label
        confirmAction  = action
        confirmGfxMode = gfxMode ?? ""
        confirmOpen    = true
    }

    function cancelConfirm() {
        confirmOpen    = false
        confirmAction  = ""
        confirmGfxMode = ""
    }

    // ── Global state ──────────────────────────────────────────────────────────
    readonly property bool anyOpen: audioOpen || networkOpen || batteryOpen
                                    || notificationsOpen || archMenuOpen
                                    || dashboardOpen || wallpaperOpen || quickOpen
                                    || clipboardOpen || contextMenuOpen || overviewOpen
                                    || barPanel !== ""

    // Whether a popup is open on that screen. The Dashboard and the overview
    // open on one screen; the others are drawn on every one.
    function openOn(screenName) {
        if (audioOpen || networkOpen || batteryOpen || notificationsOpen || archMenuOpen
            || wallpaperOpen || quickOpen || clipboardOpen || contextMenuOpen || barPanel !== "") return true
        return dashboardOpen && (dashboardScreen === "" || dashboardScreen === screenName)
            || overviewOpen && (overviewScreen === "" || overviewScreen === screenName)
    }

    function closeAll() {
        audioOpen         = false
        networkOpen       = false
        notificationsOpen = false
        batteryOpen       = false
        archMenuOpen      = false
        dashboardOpen     = false
        wallpaperOpen     = false
        quickOpen         = false
        barPanel          = ""
        clipboardOpen     = false
        contextMenuOpen   = false
        overviewOpen      = false
        cheatSheetOpen    = false
        notificationReplyId = null
    }
}
