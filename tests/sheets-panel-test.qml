//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io
import "./src"
import "./src/windows"
import "./src/bar/state"
import "./src/services"

// The clipboard, the wallpapers and the recording of the new top bars. Staged in
// the shell's root and run by tests/run-sheets-panel-test.sh.
ShellRoot {
    id: t
    property int passed: 0
    property int failed: 0
    function check(name, ok, got) {
        if (ok) t.passed++; else t.failed++
        console.warn((ok ? "  PASS  " : "  FAIL  ") + name + (ok || got === undefined ? "" : "  [" + got + "]"))
    }
    BarHost { id: host; screen: Quickshell.screens[0] }
    readonly property var win: host.bar ? host.bar.panels : null
    readonly property var slot: t.win ? t.win.slots.find(s => s.kind === "sheet") : null
    readonly property var panel: t.slot ? t.slot.panel : null
    function all(o, pred, out) {
        if (!o) return out
        if (pred(o)) out.push(o)
        for (const c of o.children || []) t.all(c, pred, out)
        return out
    }
    function named(n) { return t.all(t.panel, o => o.objectName === n, [])[0] || null }
    function keys(...a) { Quickshell.execDetached([Quickshell.env("BAR_WTYPE"), "-s", "150", ...a]) }
    // The first key of a session is lost.
    property var    calls: []
    Process { id: reader; command: ["cat", Quickshell.env("BAR_CALLS")]; stdout: StdioCollector { onStreamFinished: t.calls = text.trim().split("\n") } }
    function asked(what) { return t.calls.some(c => c.startsWith(what)) }

    property var steps: []
    property int at: 0
    Timer { id: pause; onTriggered: {
        const step = t.at++
        try { t.steps[step]() } catch (e) { t.check("step " + step + " ran", false, e + " " + e.stack); t.finish() }
    } }
    function then(ms) { pause.interval = ms; pause.restart() }
    function finish() { console.warn("sheets-panel: passed=" + t.passed + " failed=" + t.failed); Qt.exit(t.failed ? 1 : 0) }
    function look() { reader.running = true; t.then(300) }
    property int  before: 0
    property bool early: false
    Connections { target: ScreenRecService; function onRecordingChanged() { if (ScreenRecService.recording && t.panel !== null) t.early = true } }

    Component.onCompleted: {
        t.steps = [
            () => { SettingsService.set("barStyle", "drift"); t.then(1500) },
            // The clipboard.
            () => { Popups.clipboardOpen = true; t.then(1100) },
            () => { t.keys("-k", "Shift_L"); t.then(400) },
            () => {
                const l = t.named("clipList")
                t.check("the clipboard is open, with what was copied", t.panel.key === "clipboard" && l.count === 34, l && l.count)
                t.check("many entries scroll, the panel stays on the screen", l.interactive && l.contentHeight > l.height && t.panel.y + t.panel.height < Screen.height, l.height)
                t.check("the list has the keys", l.activeFocus)
                t.keys("-k", "Down", "-s", "150", "-k", "Down"); t.then(800)
            },
            () => {
                t.check("the arrows choose", t.panel.rows[t.panel.at].preview === "#8ecae6", t.panel.chosen)
                t.kept = t.all(t.panel, o => o.objectName === "clip:#8ecae6", [])[0]
                t.keys("p"); t.then(900)
            },
            () => {
                t.check("P keeps it, at the top", ClipboardService.pinned.length === 1 && t.panel.rows[0].kind === "pinned" && t.panel.rows[0].preview === "#8ecae6", JSON.stringify(ClipboardService.pinned))
                t.check("it is the same row, moved, and still chosen", t.kept !== undefined && t.all(t.panel, o => o.objectName === "clip:#8ecae6", []).every(o => o === t.kept) && t.panel.at === 0, t.panel.at)
                t.check("and it is there once", t.panel.rows.filter(r => r.preview === "#8ecae6").length === 1)
                const i = t.panel.rows.findIndex(r => r.id === "12"); t.panel.chosen = t.panel.rows[i].key; t.next = t.panel.rows[i + 1].key
                t.keys("-k", "Delete"); t.then(1100)
            },
            () => {
                t.check("Delete throws it away and goes on to the next", !t.panel.rows.some(r => r.id === "12") && t.panel.chosen === t.next, t.panel.chosen + " " + t.next)
                t.panel.chosen = t.panel.rows[1].key; t.keys("-k", "Return"); t.then(1500)
            },
            () => t.look(),
            () => {
                t.check("Enter copies it, closes and types it", t.asked("copy first text") && t.asked("type pasted") && t.panel === null, t.calls.join("; "))
                Popups.clipboardOpen = true; t.then(1100)
            },
            () => {
                t.check("opened again, nothing is chosen", t.panel.at === -1)
                t.named("clipClear").activated(); t.then(900)
            },
            () => {
                t.check("Clear leaves what is kept", t.panel.rows.length === 1 && t.panel.rows[0].kind === "pinned", t.panel.rows.length)
                t.panel.keep(t.panel.rows[0]); t.then(500)
            },
            () => {
                t.check("empty, it says so", t.panel.rows.length === 0 && !t.named("clipList").visible && t.all(t.panel, o => o.visible && o.text === "Copy something to get started", []).length > 0)
                t.keys("-k", "Escape"); t.then(1000)
            },
            () => {
                t.check("Escape closes it", !Popups.clipboardOpen && !t.win.alive)
                // The wallpapers.
                Popups.wallpaperOpen = true; t.then(1800)
            },
            () => {
                t.check("the wallpapers are there", t.panel.key === "wallpaper" && t.named("wallGrid").count === 6, t.named("wallGrid").count)
                t.check("the one in use is marked", t.all(t.panel, o => o.current === true && o.modelData !== undefined, []).map(o => o.name).join() === "four")
                t.check("the search has the keys", t.named("wallSearch").input.activeFocus)
                t.keys("thr"); t.then(700)
            },
            () => {
                t.check("typing finds one", t.panel.walls.length === 1 && t.panel.walls[0].endsWith("three.jpg"), t.panel.walls)
                t.keys("-k", "Escape"); t.then(500)
            },
            () => {
                t.check("Escape empties the search first", t.named("wallSearch").text === "" && Popups.wallpaperOpen)
                t.keys("-k", "Right"); t.then(500)
            },
            () => {
                t.next = WallpaperService.previewWall
                t.check("the arrows choose without putting it up", t.next !== "" && t.next !== WallpaperService.currentWall && WallpaperService.currentWall.endsWith("four.jpg"), t.next)
                t.keys("-k", "Return"); t.then(1800)
            },
            () => {
                t.check("Enter puts up the chosen one and closes", WallpaperService.currentWall === t.next && t.panel === null, WallpaperService.currentWall)
                Popups.wallpaperOpen = true; t.then(1300)
            },
            () => { t.named("wallColours").activated(); WallpaperService.scheme = "fidelity"; t.then(400) },
            () => {
                t.check("other colours can be applied", t.named("wallApply").visible)
                t.named("wallApply").activated(); t.then(1500)
            },
            () => {
                t.check("and are", !t.named("wallApply").visible && Popups.wallpaperOpen)
                t.named("wallFolder").activated(); t.then(300)
            },
            () => { t.keys("/nowhere", "-k", "Return"); t.then(1200) },
            () => {
                t.check("another folder is read, and an empty one says so", WallpaperService.wallpaperDir === "/nowhere" && t.all(t.panel, o => o.visible && o.text === "No wallpapers in /nowhere", []).length > 0, WallpaperService.wallpaperDir)
                Popups.closeAll(); t.then(1000)
            },
            // The recording.
            () => { ShellState.screenRecord = true; t.then(1100) },
            () => {
                t.check("setting up a recording opens its panel", t.panel !== null && t.panel.key === "record" && t.panel.shown)
                t.keys("-k", "Escape"); t.then(1000)
            },
            () => {
                t.check("Escape closes it and calls it off", t.panel === null && !ShellState.screenRecord && !ScreenRecService.recording)
                ShellState.screenRecord = true; t.then(1100)
            },
            () => { Popups.closeAll(); Popups.quickOpen = true; t.then(1100) },
            () => {
                t.check("another panel calls it off too", !ShellState.screenRecord && BarState.key === "quick", BarState.key)
                Popups.closeAll(); t.then(900)
            },
            () => { Popups.barPanel = "record"; t.then(1100) },
            () => {
                t.panel.forceActiveFocus()
                ScreenRecService.captureTarget = "region"
                t.named("recordGo").activated(); t.then(1800)
            },
            () => t.look(),
            () => {
                t.check("an area is picked, then recorded", t.asked("pick") && t.calls.some(c => c.startsWith("record ") && c.includes("-g 10,20 300x200")) && ScreenRecService.recording, t.calls.slice(-4).join("; "))
                t.check("the panel is gone before that", !t.early && t.panel === null)
                t.check("the bar says so", BarActivity.first === "record", BarActivity.first)
                Popups.barPanel = "record"; t.then(1100)
            },
            () => {
                t.check("open again it can be stopped or thrown away", t.panel !== null && t.named("recordGo").text === "Stop recording" && t.named("recordDiscard").visible)
                t.named("recordGo").activated(); t.then(1500)
            },
            () => t.look(),
            () => {
                t.check("stopped, and saved", !ScreenRecService.recording && t.asked("stopped") && t.asked("notify-send --app-name Screen Recording --icon video-x-generic --action"), t.calls.slice(-4).join("; "))
                ScreenRecService.captureTarget = "screen"
                Popups.barPanel = "record"; t.then(1100)
            },
            () => { t.named("recordGo").activated(); t.then(1600) },
            () => { t.check("the whole screen is recorded without picking", ScreenRecService.recording); Popups.barPanel = "record"; t.then(1100) },
            () => { t.named("recordDiscard").activated(); t.then(2200) },
            () => t.look(),
            () => {
                t.check("thrown away", !ScreenRecService.recording && t.calls[t.calls.length - 1].includes("Recording Discarded"), t.calls.slice(-3).join("; "))
                t.check("closed, no window is left", !t.win.alive)
                t.finish()
            }
        ]
        t.then(2000)
    }
    property string next: ""
    property var kept
}
