//@ pragma UseQApplication
import QtQuick
import Quickshell
import "./src"
import "./src/bar"
import "./src/modules/Left"
import "./src/services"

// Both workspace strips on one list. Run by tests/run-bar-workspaces-test.sh.
ShellRoot {
    id: t
    property int passed: 0
    property int failed: 0
    function check(name, ok, got) {
        if (ok) t.passed++; else t.failed++
        console.warn((ok ? "  PASS  " : "  FAIL  ") + name + (ok ? "" : "  [" + got + "]"))
    }
    PanelWindow {
        anchors { top: true; left: true; right: true }
        implicitHeight: 90
        Workspaces { id: old }
        BarWorkspaces { id: fresh; y: 45; ink: Theme.textPrimary; onLight: false }
    }
    // The figures a strip shows, left to right, and the one marked.
    function texts(it, out) {
        for (const c of it.children) {
            if (!c.visible || c.width < 2 && c.children.length) continue
            if (typeof c.text === "string" && /^\d+$/.test(c.text)) out.push([c.mapToItem(null, 0, 0).x, c.text])
            t.texts(c, out)
        }
        return out
    }
    function shows(strip) { return t.texts(strip, []).sort((a, b) => a[0] - b[0]).map(x => x[1]).join(" ") }
    function space(n, here, urgent) { return { id: n, idx: n, ref: n, name: String(n), output: "", isActive: !!here, isFocused: !!here, isUrgent: !!urgent, occupied: true } }
    // Hyprland: ids 1, 2, 5 and an 11 of the user's; ten places. niri: other ids, places from 1.
    readonly property var cases: [
        ["Hyprland, 1 2 5 and 11", 10, [t.space(1), t.space(2, true), t.space(5, false, true), t.space(11)], "1 2 5 11"],
        ["Hyprland, on an empty 7", 10, [t.space(1), t.space(7, true)], "1 7"],
        ["niri, three", 0, [1, 2, 3].map(n => Object.assign(t.space(n, n === 3), { id: n * 40 })), "1 2 3"]
    ]
    property int at: 0
    Timer {
        running: true; repeat: true; interval: 1500
        onTriggered: {
            if (t.at > 0) {
                const c = t.cases[t.at - 1], a = t.shows(old), b = t.shows(fresh)
                t.check(c[0] + ": the new bar shows " + c[3], b === c[3], b)
                t.check(c[0] + ": the classic bar shows the same", a === b, a + " | " + b)
            }
            if (t.at === t.cases.length) {
                console.warn("bar-workspaces: passed=" + t.passed + " failed=" + t.failed)
                Qt.exit(t.failed ? 1 : 0); return
            }
            CompositorService.workspaceSlots = t.cases[t.at][1]
            CompositorService.workspaces = t.cases[t.at][2]
            t.at++
        }
    }
}
