//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io
import "./src"
import "./src/windows"
import "./src/bar/state"
import "./src/services"
import "./src/modules/Overview/overview.js" as O

// The workspace view of the new top bars on niri (tests/lib/fake-niri.py), with
// a real pointer. Staged in the shell's root by tests/run-cards-drag-test.sh.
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
    readonly property var panel: { const s = t.win ? t.win.slots.find(s => s.kind === "card") : null; return s ? s.panel : null }
    function all(obj, pred, out) {
        if (!obj) return out
        if (pred(obj)) out.push(obj)
        for (const c of obj.children || []) t.all(c, pred, out)
        return out
    }
    property var grid: null
    function close(a, b, by) { return Math.abs(a - b) <= (by || 1.5) }

    // What was asked of the compositor.
    FileView { id: asked; path: Quickshell.env("NIRI_LOG"); blockLoading: true; printErrors: false }
    function log(name) {
        asked.reload(); asked.waitForJob()
        return (asked.text() || "").split("\n").filter(l => l !== "").map(l => JSON.parse(l)).filter(a => a[0] === name).map(a => a[1])
    }
    // A point of the grid on the output.
    function at(x, y) { const p = t.grid.mapToItem(null, x, y); return [String(Math.round(p.x)), String(Math.round(p.y))] }
    function middle(handle) {
        const rec = t.grid.byHandle[handle], o = t.grid.origin(t.grid.indexOfWs(rec.workspaceId)), r = t.grid.rectOf(rec)
        return { x: o.x + r.x + r.w / 2, y: o.y + r.y + r.h / 2 }
    }
    function cell(i) { const o = t.grid.origin(i); return { x: o.x + t.grid.cell.w * 0.5, y: o.y + t.grid.cell.h * 0.5 } }
    function pointer(steps) { Quickshell.execDetached([Quickshell.env("BAR_PYTHON"), Quickshell.env("BAR_POINTER"), "1920", "1080"].concat(steps)) }
    // Press on a window, go to `to`, stay there `hold` ms, let go.
    function drag(handle, to, hold) {
        const a = t.middle(handle)
        t.pointer(["move", ...t.at(a.x, a.y), "wait", "120", "down", "move", ...t.at(a.x + 5, a.y + 4), "move", ...t.at(a.x + 30, a.y + 10),
                   "move", ...t.at((a.x + to.x) / 2, (a.y + to.y) / 2), "move", ...t.at(to.x, to.y), "wait", String(hold), "up"])
    }
    function wid(title) { return Object.keys(t.grid.byHandle).find(h => t.grid.byHandle[h].title === title) }

    property var flown: []
    FrameAnimation { running: t.grid !== null && t.grid.flying; onTriggered: t.flown.push({ x: t.grid._mix("x"), y: t.grid._mix("y") }) }

    property var from: null
    property var steps: []
    property int now: 0
    Timer { id: pause; onTriggered: {
        const step = t.now++
        try { t.steps[step]() } catch (e) { t.check("step " + step + " ran", false, e); t.finish() }
    } }
    function then(ms) { pause.interval = ms; pause.restart() }
    function finish() {
        console.warn("cards-drag: passed=" + t.passed + " failed=" + t.failed)
        Qt.exit(t.failed ? 1 : 0)
    }

    Component.onCompleted: {
        t.steps = [
            () => { SettingsService.set("barStyle", "drift"); t.then(1500) },
            () => { Popups.overviewOpen = true; t.then(1600) },
            () => {
                t.grid = t.all(t.panel, o => o.objectName === "overviewGrid", [])[0] || null
                const g = t.grid
                t.check("on niri the shell knows it is on niri", CompositorService.can.windowPlaces && !CompositorService.can.windowGeometry)
                t.check("this output's three workspaces, not the other one's", g.count === 3 && [0, 1, 2].map(i => g.nameOf(i)).join() === "1,2,3", g.count)
                t.check("the one in use is marked", g.activeIndex === 0, g.activeIndex)
                const l = g.rectOf(g.byHandle[t.wid("Left")]), r = g.rectOf(g.byHandle[t.wid("Right")])
                t.check("two columns lie side by side at their size", l.x < r.x && t.close(l.w, r.w) && l.x + l.w <= r.x + 1
                        && t.close(l.w / g.cell.w, 940 / 1920, 0.02) && t.close(l.h / g.cell.h, 1000 / 1080, 0.02), JSON.stringify([l, r, g.cell]))
                t.check("nothing is moved by looking", t.log("MoveWindowToWorkspace").length === 0)
                t.from = t.middle(t.wid("Right"))
                t.drag(t.wid("Right"), t.cell(2), 900); t.then(1000)
            },
            () => {
                const g = t.grid, to = t.cell(2)
                t.check("held, the picture is exactly under the pointer", g.dragging && t.close(g.dragPos.x + g.dragSize.width / 2, to.x) && t.close(g.dragPos.y + g.dragSize.height / 2, to.y),
                        g.dragging + " " + g.dragPos + " " + JSON.stringify(to))
                t.check("it shows where it would land, and says so", g.dropIndex === 2 && /to workspace 3$/.test(g.caption), g.dropIndex + " " + g.caption)
                t.check("…and has not gone yet", t.log("MoveWindowToWorkspace").length === 0)
                t.flown = []; t.then(1500)
            },
            () => {
                const g = t.grid, asked = t.log("MoveWindowToWorkspace"), rec = g.byHandle[t.wid("Right")]
                t.check("let go, it is sent to that workspace, once, and the view does not follow", asked.length === 1 && asked[0].window_id === 2 && asked[0].reference.Id === 13 && asked[0].focus === false, JSON.stringify(asked))
                t.check("it is there", rec.workspaceId === 13 && !g.flying && !g.dragging && Popups.overviewOpen)
                const a = t.flown[0], b = t.flown[t.flown.length - 1], home = t.middle(t.wid("Right")), r = g.rectOf(rec)
                t.check("it travelled from the pointer to its place (" + t.flown.length + " frames)", t.flown.length > 3 && t.close(a.x + g.dragSize.width / 2, t.cell(2).x, 4) && t.close(b.x, home.x - r.w / 2, 4), JSON.stringify([a, b, home]))
                const left = g.rectOf(g.byHandle[t.wid("Left")])
                t.check("the one left behind keeps its size", t.close(left.w / g.cell.w, 940 / 1920, 0.02))
                t.drag(t.wid("Left"), t.cell(1), 2200); t.then(1000)
            },
            () => { t.check("a second drag is on its way", t.grid.dragging)
                    Quickshell.execDetached([Quickshell.env("BAR_WTYPE"), "-s", "300", "-k", "Escape"]); t.then(900) },
            () => {
                t.check("Escape lets go of the window and keeps the view", !t.grid.dragging && Popups.overviewOpen, "dragging " + t.grid.dragging + ", open " + Popups.overviewOpen + ", keys at " + t.win.contentItem.Window.activeFocusItem)
                t.then(1700)
            },
            () => {
                t.check("…and it is back where it was, with nothing asked", t.log("MoveWindowToWorkspace").length === 1 && t.log("FocusWindow").length === 0
                        && t.grid.byHandle[t.wid("Left")].workspaceId === 11 && !t.grid.flying && t.grid.dragWin === null && Popups.overviewOpen, JSON.stringify(t.log("MoveWindowToWorkspace")) + " " + t.grid.flying + " " + Popups.overviewOpen)
                const o = t.grid.origin(0)
                t.flown = []; t.drag(t.wid("Left"), { x: o.x + t.grid.cell.w / 2, y: -60 }, 300); t.then(1900)
            },
            () => {
                t.check("dropped beside the workspaces it goes home", t.log("MoveWindowToWorkspace").length === 1 && t.flown.length > 3 && !t.grid.flying && Popups.overviewOpen, t.flown.length)
                t.from = t.middle(t.wid("Stuck")); t.flown = []
                t.drag(t.wid("Stuck"), t.cell(0), 200); t.then(2600)
            },
            () => {
                const b = t.flown[t.flown.length - 1], r = t.grid.rectOf(t.grid.byHandle[t.wid("Stuck")])
                t.check("one the compositor will not move comes back", t.log("MoveWindowToWorkspace").length === 2 && !t.grid.flying && b && t.close(b.x + r.w / 2, t.from.x, 4), JSON.stringify([b, t.from]))
                const m = t.middle(t.wid("Alone")); t.pointer(["click", ...t.at(m.x, m.y)]); t.then(1500)
            },
            () => {
                const f = t.log("FocusWindow")
                t.check("a click on a window goes to it and closes the view", f.length === 1 && f[0].id === 3 && !Popups.overviewOpen, JSON.stringify(f))
                Popups.overviewOpen = true; t.then(1500)
            },
            () => { Quickshell.execDetached([Quickshell.env("BAR_WTYPE"), "-s", "300", "-k", "Right", "-k", "Right", "-k", "Return"]); t.then(1500) },
            () => {
                const f = t.log("FocusWorkspace")
                t.check("two arrows and Return go to the third workspace", f.length === 1 && (f[0].reference.Index === 3 || f[0].reference.Id === 13) && !Popups.overviewOpen, JSON.stringify(f))
                t.check("closed, nothing is on screen", !t.win.alive)
                t.finish()
            }
        ]
        t.then(2000)
    }
}
