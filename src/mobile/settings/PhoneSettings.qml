pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../"
import "pages.js" as Pages

// ─────────────────────────────────────────────────────────────────────────────
// PhoneSettings — whether Rime Settings is open, and at which page.
//
// The app is an ordinary window of the shell's own process, as Nexus is on the
// desktop: SettingsService reads settings.json once and writes all of it, so it
// can have one owner, and Do Not Disturb and night light live only here.
//
//     rime-shell-mobile ipc call phonesettings open display
//
// bin/rime-settings makes that call, so the app's icon does too.
// ─────────────────────────────────────────────────────────────────────────────
Singleton {
    id: root

    readonly property string appId: "org.rimeos.Settings"    // shell-mobile.qml's AppId pragma
    property bool open: false
    property string page: ""            // "" is the list of pages

    // Its window, once the compositor has one.
    readonly property var top: MobileState.recents.find(t => t.appId === root.appId) ?? null
    property bool _wanted: false
    property Item view: null            // SettingsView, while there is one

    // The page over the list comes with a finger from the side (BackPull). Not a
    // hardware test, which covers the page and has its own way out.
    readonly property bool _pages: root.open && root.view !== null && root.page !== "" && HardwareState.test === ""
    on_PagesChanged: BackPull.tell(root.appId, root._pages ? { at: part => root.view.pull(part), end: (go, speed) => root.view.letGo(go, speed) } : null)

    function show(id) {
        if (id !== "" && Pages.page(id) === null) return false
        // Opened from its icon it keeps the page it was left at.
        if (id !== "" || !root.open) root.page = id
        root.open = true
        root._wanted = true
        root._raise()
        return true
    }
    // An app that opens by itself waits in the switcher. This one was asked for.
    function _raise() {
        if (!root._wanted || root.top === null) return
        root._wanted = false
        if (MobileState.launching === null && !(MobileState.view === "app" && MobileState.current === root.top))
            MobileState.openApp(root.top)
    }
    onTopChanged: Qt.callLater(root._raise)
    // From one of the shell's own panels, which gives way to it.
    readonly property Connections _asked: Connections {
        target: MobileState
        function onSettingsAsked(page) { MobileState.closeSheet(); MobileState.setShade(false); root.show(page) }
    }

    // One step back; from the list there is none.
    function back() {
        if (root.page === "") return false
        root.page = Pages.page(root.page)?.under ?? ""
        return true
    }
    function closed() { root.open = false; root.page = ""; root._wanted = false }

    IpcHandler {
        target: "phonesettings"
        function open(page: string): string { return root.show(page) ? "settings open at " + (root.page || "the list") : "unknown page: " + page }
        function current(): string { return root.open ? root.page || "list" : "closed" }
        // Test hook: the middle of the control with this label, in the window's
        // units, scrolled into sight. "" when there is none.
        function where(label: string): string {
            const at = root.view ? root.view.where(label) : null
            return at ? Math.round(at.x) + " " + Math.round(at.y) : ""
        }
    }
}
