//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io
import "./src"
import "./src/windows"
import "./src/bar/state"
import "./src/popups"
import "./src/nexus"
import "./src/services"
import "./src/components/controls"

// The Rime menu, window layout, open windows, update and keyboard panels of the
// new top bar. Staged in the shell's root and run by tests/run-left-panel-test.sh.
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
    readonly property var be: CompositorService.backend     // staged with a list of windows and two layouts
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
    function open(key) { Popups.closeAll(); if (key === "menu") Popups.archMenuOpen = true; else Popups.barPanel = key }
    function type(...args) { Quickshell.execDetached([Quickshell.env("BAR_WTYPE"), ...args]) }

    // The area over everything beside the body that swallows a click.
    function guard() { const l = t.all(t.win.contentItem, o => o.acceptedButtons === Qt.AllButtons && o.width === t.win.width && o.height === t.win.height, []); return l.length === 2 ? l[1].enabled : l.length }

    // What was run, in place of the real thing.
    readonly property string record: Quickshell.env("BAR_RECORD")
    property string ran: ""
    Process { id: cat; command: ["cat", t.record]; stdout: StdioCollector { onStreamFinished: t.ran = this.text.trim() } }
    function look() { t.ran = "?"; cat.running = true }
    function wipe() { Quickshell.execDetached(["sh", "-c", ": > \"$1\"", "sh", t.record]) }
    function put(which, text) { Quickshell.execDetached(["sh", "-c", "printf '%s' \"$2\" > \"$1\"", "sh", Quickshell.env(which), text]) }

    property var steps: []
    property int at: 0
    Timer { id: pause; onTriggered: {
        const step = t.at++
        try { t.steps[step]() } catch (e) { t.check("step " + step + " ran", false, e); t.finish() }
    } }
    function then(ms) { pause.interval = ms; pause.restart() }
    function finish() { console.warn("left-panel: passed=" + t.passed + " failed=" + t.failed); Qt.exit(t.failed ? 1 : 0) }

    // Ask, answer yes, and see what ran.
    function power(label, verb, question, yes) {
        return [
            () => { t.wipe(); t.open("menu"); t.then(700) },
            () => { t.press(label); t.then(700) },
            () => {
                t.look()
                t.check(label + " asks first", t.shows(question) && t.panel().asking === verb && t.named("askYes") !== undefined && t.named("askYes").text === yes, t.labels().join("|"))
                t.then(150)
            },
            () => { t.check(label + ": nothing ran for the question", t.ran === "", t.ran); t.press("askYes"); t.then(700) },
            () => { t.look(); t.then(150) },
            () => { t.check(label + ": yes runs it, once, and closes the menu", t.ran === verb && !Popups.anyOpen, t.ran + " " + Popups.anyOpen); t.then(20) }
        ]
    }

    Component.onCompleted: {
        t.steps = [
            () => { SettingsService.set("barStyle", "drift"); t.put("RIME_UPDATE_STATE", "state=none\nrunning=2026.12.31.2\n"); t.then(900) },

            // ── The Rime menu ────────────────────────────────────────────────
            () => { t.open("menu"); t.then(900) },
            () => {
                const want = ["Settings", "Wallpaper", "Shortcuts", "Lock", "Sleep", "Log out", "Gaming Mode", "Windows", "Restart", "Shut down"]
                t.check("the menu has all there is, in order", t.labels().join() === want.join(), t.labels().join())
                const about = t.all(t.panel(), o => o.objectName === "menuAbout", [])[0]
                t.check("it says the release and how long it is up", about && /^2026\.12\.31\.2, (up \d+ (minute|hour|day)s?|just started)$/.test(about.text), about && about.text)
                t.check("shortcuts are beside what they open", t.named("Settings").Accessible.description === "Super I" || t.named("Settings").Accessible.description.startsWith("Super "), t.named("Settings").Accessible.description)
                t.check("the classic menu is not there as well", Popups.barPanels.menu !== undefined)
                PowerActions.windowsAvailable = false; PowerActions.gamingModeAvailable = false; t.then(300)
            },
            () => {
                t.check("without Windows and Gaming Mode there are no rows for them", !t.labels().includes("Windows") && !t.labels().includes("Gaming Mode") && t.labels().includes("Shut down"), t.labels().join())
                PowerActions.windowsAvailable = true; PowerActions.gamingModeAvailable = true; t.then(200)
            },

            // Asking first.
            () => {
                t.wipe(); t.press("Shut down"); t.press("askYes"); t.press("askYes")
                t.check("its answer is red from the first frame", t.all(t.named("askYes"), o => o.color !== undefined && Qt.colorEqual(o.color, Theme.dangerFill), []).length === 1)
                t.check("a click beside the body as it shrinks does not close it", t.guard() === true); t.then(200)
            },
            () => { t.press("askYes"); t.then(300) },
            () => { t.press("askYes"); t.look(); t.then(200) },
            () => {
                t.check("a moment later a click beside it closes it again", t.guard() === false)
                t.check("quick clicks never say yes", t.ran === "" && t.panel() !== null && t.panel().asking === "shutdown", t.ran)
                t.check("the question has the keyboard, on its answer", t.named("askYes").activeFocus)
                t.check("the menu behind the question cannot be pressed", !t.labels().includes("Restart"), t.labels().join())
                t.type("-s", "300", "-k", "Escape"); t.then(700)
            },
            () => {
                t.check("Escape takes the question back, not the menu", t.panel() !== null && t.panel().asking === "" && Popups.archMenuOpen)
                t.check("and the row has the keyboard again", t.named("Shut down") !== undefined && t.named("Shut down").activeFocus)
                // Held down, Return repeats for much longer than the question waits.
                t.wipe(); t.type("-s", "300", "-P", "Return", "-s", "1900", "-p", "Return"); t.then(2800)
            },
            () => { t.look(); t.then(200) },
            () => {
                t.check("a held Return asks and never answers", t.ran === "" && t.panel() !== null && t.panel().asking === "shutdown", t.ran + " " + (t.panel() && t.panel().asking))
                t.press("Cancel"); t.then(600)
            },
            () => {
                t.check("Cancel goes back", t.panel() !== null && t.panel().asking === "" && t.labels().includes("Shut down"))
                t.press("Restart"); t.then(600)
            },
            () => { Popups.closeAll(); t.then(900) },
            () => { t.look(); t.open("menu"); t.then(900) },
            () => {
                t.check("clicking away calls it off, and the menu opens as itself", t.ran === "" && t.panel().asking === "" && t.labels().includes("Restart"), t.ran)
                t.press("Sleep"); t.then(700)
            },
            () => { t.look(); t.then(200) },
            () => { t.check("Sleep runs at once", t.ran === "suspend" && !Popups.anyOpen, t.ran); t.open("menu"); t.then(700) },
            () => { t.press("Lock"); t.then(500) },
            () => { t.check("Lock locks at once", LockState.locked && !Popups.anyOpen); LockState.locked = false; t.then(100) },
            ...t.power("Shut down", "shutdown", "Shut down?", "Shut down"),
            ...t.power("Restart", "reboot", "Restart?", "Restart"),
            ...t.power("Log out", "logout", "Log out?", "Log out"),
            ...t.power("Windows", "windows", "Restart into Windows?", "Restart"),
            ...t.power("Gaming Mode", "gamingmode", "Switch to Gaming Mode?", "Switch"),
            () => { t.open("menu"); t.then(600) },
            () => { t.press("Settings"); t.then(300) },
            () => { t.check("Settings opens the settings", NexusState.open && !Popups.archMenuOpen); NexusState.close(); t.open("menu"); t.then(600) },
            () => { t.press("Shortcuts"); t.then(300) },
            () => { t.check("Shortcuts opens the sheet", Popups.cheatSheetOpen && !Popups.archMenuOpen); t.open("menu"); t.then(700) },
            () => { t.press("Wallpaper"); t.then(300) },
            () => { t.check("Wallpaper opens the wallpapers", Popups.wallpaperOpen && !Popups.archMenuOpen); Popups.closeAll(); t.then(600) },

            // ── Window layout ────────────────────────────────────────────────
            () => { t.open("layout"); t.then(800) },
            () => {
                t.check("the layout in use is marked", t.labels().length === 4 && t.labels()[0].endsWith(", in use") && !t.labels()[1].endsWith(", in use"), t.labels().join("|"))
                t.panel().targets()[1].activated(); t.then(400)
            },
            () => {
                t.check("choosing one sets it, and the panel stays", t.be.layoutName === t.be.layouts[1] && t.panel() !== null && t.labels()[1].endsWith(", in use"), t.be.layoutName)
                t.be.layouts = []; t.then(400)
            },
            () => { t.check("where nothing is tiled it says so", t.shows("Windows are not tiled on this desktop")); t.then(20) },

            // ── Keyboard ─────────────────────────────────────────────────────
            () => { t.open("keyboard"); t.then(800) },
            () => {
                t.check("every keyboard layout, the one in use marked", t.labels().join("|") === "English (US), in use|German|Greek", t.labels().join("|"))
                t.press("Greek"); t.then(300)
            },
            () => {
                t.check("a layout is picked by its place, not stepped to", t.be.keyboardLayouts.index === 2 && t.labels()[2] === "Greek, in use", t.be.keyboardLayouts.index)
                t.be.keyboardLayouts = ({ labels: ["US"], names: ["English (US)"], index: 0 }); t.then(300)
            },
            () => { t.check("with one layout it says so", t.shows("Only one keyboard layout is set up")); t.then(20) },

            // ── Open windows ─────────────────────────────────────────────────
            () => { t.open("windows"); t.then(800) },
            () => {
                t.check("every window, by its app", t.labels().filter(l => l.startsWith("Close ")).length === 3 && t.labels()[t.labels().length - 1] === "All apps", t.labels().join("|"))
                t.check("with its workspace and title", t.labels()[0].includes("notes.txt"), t.labels()[0])
                t.press(t.labels()[1]); t.then(100)
            },
            () => { t.check("its cross closes it", t.be.said.join() === "close a", t.be.said.join()); t.then(900) },
            () => {
                t.check("the row folds away and the others stay", t.labels().filter(l => l.startsWith("Close ")).length === 2 && t.panel() !== null && !t.panel().targets()[0].Accessible.name.includes("notes.txt"), t.labels().join("|"))
                t.be.said = []; t.panel().targets()[0].activated(); t.then(400)
            },
            () => {
                t.check("a window is gone to, and the panel closes", t.be.said.join() === "focus b" && !Popups.anyOpen, t.be.said.join())
                t.open("windows"); t.then(900)
            },
            () => { t.be.windows = []; t.then(1100) },
            () => {
                t.check("when the last one closes it says so", t.shows("No windows open"))
                const many = []; for (let i = 0; i < 40; i++) many.push({ handle: "w" + i, title: "A document with a very long name, number " + i, appId: "org.example.Editor", workspaceId: -1, output: "", focused: i === 0 })
                t.be.windows = many; t.then(900)
            },
            () => {
                const p = t.panel(), last = p.targets()[p.targets().length - 1].mapToItem(p, 0, 0)
                t.check("forty windows scroll, and All apps stays in reach", p.height <= p.maxHeight + 0.5 && last.y + 38 <= p.height, last.y + " of " + p.height)
                t.press("All apps"); t.then(400)
            },
            () => { t.check("All apps opens the launcher", Popups.dashboardOpen && Popups.dashboardPage === "launcher"); Popups.closeAll(); t.then(700) },

            // ── Update ───────────────────────────────────────────────────────
            () => { t.wipe(); t.open("update"); t.then(800) },
            () => {
                t.check("up to date, it says so and offers nothing to install", t.shows("Up to date") && t.labels().join() === "Update settings", t.labels().join())
                t.put("RIME_UPDATE_STATE", "state=available\ndigest=sha256:abc\nrelease=2027.01.05\nrunning=2026.12.31.2\n"); t.then(900)
            },
            () => {
                t.check("an update says which one", t.shows("2027.01.05 is ready") && t.shows("You have 2026.12.31.2."), t.labels().join())
                t.press("updateNow"); t.then(500)
            },
            () => { t.look(); t.then(200) },
            () => {
                t.check("Update now has the system update itself, with no terminal", t.ran === "busctl --system --timeout=600 call org.rimeos.Rimed1 /org/rimeos/Rimed1 org.rimeos.Rimed1.Updates Apply", t.ran)
                t.check("and Settings shows it", !Popups.anyOpen && NexusState.open && NexusState.page === "updates" && UpdateRunService.active, NexusState.page + " " + UpdateRunService.run.phase)
                NexusState.close()
                UpdateRunService._starting = false
                t.wipe(); t.put("RIME_LIVE_STATUS", Quickshell.env("BAR_PENDING")); t.open("update"); t.then(1200)
            },
            () => {
                t.check("installed, it asks for the restart", t.named("updateFinish") !== undefined && t.named("updateFinish").text === "Restart", t.labels().join() + " " + UpdateStateService.indicator.kind)
                t.press("updateFinish"); t.press("askYes"); t.then(300)
            },
            () => { t.look(); t.then(200) },
            () => { t.check("and that restart asks first as well", t.ran === "" && t.shows("Restart?"), t.ran); t.then(500) },
            () => { t.press("askYes"); t.then(500) },
            () => { t.look(); t.then(200) },
            () => { t.check("yes restarts", t.ran === "reboot" && !Popups.anyOpen, t.ran); t.finish() }
        ]
        t.then(2000)
    }
}
