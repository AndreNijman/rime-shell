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
    property bool clipboardOpen:     false
    // Desktop right-click menu. Replaces the compositor's own root menu; see
    // popups/ContextMenu.qml.
    property bool contextMenuOpen:   false
    // The workspace overview (SUPER+Tab): every workspace of the focused one's
    // group of ten, its windows live, out of the centre notch. popups/Overview.qml.
    property bool overviewOpen:      false
    property string overviewScreen:  ""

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

    // ── Per-popup trigger hover state ─────────────────────────────────────────
    property bool archMenuTriggerHovered: false
    property bool audioTriggerHovered:         false
    property bool networkTriggerHovered:       false
    property bool notificationsTriggerHovered: false
    property bool wallpaperTriggerHovered:     false
    property bool quickTriggerHovered: false

    // ── Universal popup behavior settings ─────────────────────────────────────
    property int  slideDuration:   Theme.animDuration
    property int  hoverCloseDelay: Theme.animDuration + 200   // delay after hover leaves before closing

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

    // Every surface was told to close. Edge triggers listen, so a pointer left
    // resting on one does not open again what was just closed (EdgeIntent).
    signal allClosed()

    function closeAll() {
        audioOpen         = false
        networkOpen       = false
        notificationsOpen = false
        batteryOpen       = false
        archMenuOpen      = false
        dashboardOpen     = false
        wallpaperOpen     = false
        quickOpen         = false
        clipboardOpen     = false
        contextMenuOpen   = false
        overviewOpen      = false
        notificationReplyId = null
        allClosed()
    }
}
