//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.SystemTray
import "./src"
import "./src/windows"
import "./src/bar/state"
import "./src/popups"
import "./src/services"
import "./src/components/controls"

// The background apps panel of the new top bar and the menus of its items.
// Staged in the shell's root and run by tests/run-tray-panel-test.sh.
ShellRoot {
    id: t
    property int passed: 0
    property int failed: 0
    function check(name, ok, got) {
        if (ok) t.passed++; else t.failed++
        console.warn((ok ? "  PASS  " : "  FAIL  ") + name + (ok || got === undefined ? "" : "  [" + got + "]"))
    }
    BarHost { id: host; screen: Quickshell.screens[0] }
    PopupLayer { id: old; topBar: host.bar; leftBorder: host.bar; rightBorder: host.bar; bottomBorder: host.bar }

    readonly property var win: host.bar ? host.bar.panels : null
    function panel() { const s = t.win ? t.win.slots.find(s => s.panel !== null) : null; return s ? s.panel : null }
    function all(obj, pred, out) {
        if (!obj) return out
        if (pred(obj)) out.push(obj)
        for (const c of obj.children || []) t.all(c, pred, out)
        return out
    }
    function named(name) { return t.panel() ? t.panel().targets().find(c => c.objectName === name || c.Accessible.name === name) : undefined }
    function press(name) { const c = t.named(name); if (c) c.activated(); else t.check("there is a " + name + " to press", false, t.panel() ? t.panel().targets().map(c => c.Accessible.name).join("|") : "no panel") }
    function shows(text) { return t.panel() !== null && t.all(t.panel(), o => o.text === text && o.visible && o.opacity > 0, []).length > 0 }
    function labels() { return t.panel() ? t.panel().targets().map(c => c.Accessible.name) : [] }
    function open(key) { Popups.closeAll(); Popups.barPanel = key }
    function type(...args) { Quickshell.execDetached([Quickshell.env("BAR_WTYPE"), ...args]) }

    // What was run, in place of the real thing.
    readonly property string record: Quickshell.env("BAR_RECORD")
    property string ran: ""
    Process { id: cat; command: ["cat", t.record]; stdout: StdioCollector { onStreamFinished: t.ran = this.text.trim() } }
    function look() { t.ran = "?"; cat.running = true }
    function wipe() { Quickshell.execDetached(["sh", "-c", ": > \"$1\"", "sh", t.record]) }

    // How short the panel got while its menu came.
    property real low: -1
    FrameAnimation { running: t.low >= 0 && t.panel() !== null; onTriggered: t.low = Math.min(t.low, t.panel().height) }
    property real before: 0

    property var steps: []
    property int at: 0
    Timer { id: pause; onTriggered: {
        const step = t.at++
        try { t.steps[step]() } catch (e) { t.check("step " + step + " ran", false, e); t.finish() }
    } }
    function then(ms) { pause.interval = ms; pause.restart() }
    function finish() { console.warn("tray-panel: passed=" + t.passed + " failed=" + t.failed); Qt.exit(t.failed ? 1 : 0) }

    function tell(signal, which) { Quickshell.execDetached(["kill", "-" + signal, Quickshell.env(which)]) }
    function row(name) { return t.named(name) }
    function item(label) { return t.all(t.panel(), o => o.label === label && o.markable !== undefined && t.live(o), [])[0] }
    function live(o) { for (let p = o; p && p !== t.panel(); p = p.parent) if (!p.visible || !p.enabled && p.isBarPanel) return false; return true }

    Component.onCompleted: {
        t.steps = [
            () => { SettingsService.set("barStyle", "drift"); t.then(1500) },
            () => { t.check("both apps are in the tray", SystemTray.items.values.length === 2, SystemTray.items.values.length); t.open("tray"); t.then(900) },
            () => {
                t.check("each app is a row, with a way to its menu", t.labels().join("|") === "Chat, long name|Menu of Chat, long name|Sync|Menu of Sync", t.labels().join("|"))
                t.press("Sync"); t.then(400)
            },
            () => { t.look(); t.then(200) },
            () => { t.check("a press is the app's own click, and closes the panel", t.ran === "ACTIVATED" && !Popups.anyOpen, t.ran); t.wipe(); t.open("tray"); t.then(800) },
            () => {
                const sync = t.all(t.panel(), o => o.roll !== undefined && o.name === "Sync", [])[0]
                sync.second(); sync.roll(0, 120); t.then(400)
            },
            () => { t.look(); t.then(200) },
            () => { t.check("the middle button and the wheel are the app's, and the panel stays", t.ran === "SECOND\nSCROLLED 120" && t.panel() !== null, t.ran); t.wipe(); t.then(100) },
            () => { t.low = t.before = t.panel().height; t.press("Menu of Chat, long name"); t.then(900) },
            () => {
                t.check("the body does not shrink while the app is asked for its menu", t.low === t.before && t.panel().height > t.before, t.before + " " + t.low); t.low = -1
                t.check("its menu comes in the same place", t.panel() !== null && t.panel().inMenu && t.shows("Chat, long name") && t.labels().join("|") === "Back|Open|Notifications|Status|Start with the computer|Quit", t.labels().join("|"))
                t.check("a disabled entry is shown and cannot be pressed", t.item("Updating") !== undefined && !t.item("Updating").act)
                t.check("a check mark is a check mark", t.item("Notifications").markable && t.item("Notifications").marked && !t.item("Start with the computer").marked && t.named("Notifications").Accessible.checked)
                t.check("an entry's icon is there, and one the computer does not have is left out", String(t.item("Open").picture) !== "" && t.item("Quit").picture === "", t.item("Open").picture + " " + t.item("Quit").picture)
                t.check("only the entry with more to it says so", t.item("Status").more && !t.item("Quit").more)
                t.press("Status"); t.then(900)
            },
            () => {
                t.check("a menu in the menu", t.shows("Status") && t.labels().join("|") === "Back|Online|Away|More", t.labels().join("|"))
                t.check("with radio dots", t.item("Online").radio && t.item("Online").marked && !t.item("Away").marked)
                t.press("More"); t.then(900)
            },
            () => {
                t.check("and one deeper", t.labels().join("|") === "Back|Invisible", t.labels().join("|"))
                t.press("Back"); t.then(900)
            },
            () => {
                t.check("Back goes one up, and what is there still works", t.labels().join("|") === "Back|Online|Away|More", t.labels().join("|"))
                t.type("-s", "300", "-k", "Escape"); t.then(900)
            },
            () => {
                t.check("so does Escape", t.panel() !== null && t.labels().includes("Start with the computer"), t.labels().join("|"))
                t.press("Status"); t.then(700)
            },
            () => { t.press("More"); t.then(700) },
            () => { t.press("Invisible"); t.then(500) },
            () => { t.look(); t.then(200) },
            () => {
                t.check("a choice three menus down reaches the app, once", t.ran === "CLICKED Invisible" && !Popups.anyOpen, t.ran)
                t.wipe(); t.open("tray"); t.then(800)
            },
            () => {
                t.check("it opens on the list again", !t.panel().inMenu && t.labels().includes("Sync"), t.labels().join("|"))
                t.press("Menu of Chat, long name"); t.then(700)
            },
            () => { t.press("Status"); t.then(700) },
            () => { t.tell("USR1", "BAR_TRAY_A"); t.then(1300) },
            () => {
                t.check("a menu the app takes away leaves the one above it", t.panel() !== null && t.panel().inMenu && t.panel().way.length === 1 && t.labels().join("|") === "Back|Open|Notifications|Start with the computer|Quit", t.labels().join("|"))
                t.tell("TERM", "BAR_TRAY_A"); t.then(1500)
            },
            () => {
                t.check("an app that ends while its menu is open leaves the list", t.panel() !== null && !t.panel().inMenu && t.labels().join("|") === "Sync|Menu of Sync", t.labels().join("|"))
                t.tell("TERM", "BAR_TRAY_B"); t.then(1500)
            },
            () => {
                t.check("with none left it says so", t.panel() !== null && t.shows("No apps in the background"), t.labels().join("|"))
                Popups.closeAll(); t.then(900)
            },
            () => {
                t.check("and the bar's arrow is gone", t.all(host.bar.contentItem, o => o.objectName === "barTray" && o.visible, []).length === 0)
                t.finish()
            }
        ]
        t.then(2500)
    }
}
