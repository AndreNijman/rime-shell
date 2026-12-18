import QtQuick
import Quickshell
import "../src"
import "../src/popups"

// ─────────────────────────────────────────────────────────────────────────────
// home-fit-test.qml — the real Dashboard, open on Home, on a headless output
// of the size tests/run-home-fit-test.sh asked for (1366x768 and 1920x1080).
// Nothing on the page may be cut:
//
//   no text is elided    every visible Text on Home reports truncated=false
//   no text is cut       a visible Text inside a clipping item (a card, the
//                        tile list) is either wholly inside it or wholly
//                        outside (scrolled away); never through it. This is
//                        what the last quick-settings row failed at 1080p.
//   no labels vanish     the Clock card's tabs show their labels, beside or
//                        under the icons
//   the title is shown   the player card's title has at least its own width
//
// Prints "PASS/FAIL <name>" and "passed=N failed=M".
// ─────────────────────────────────────────────────────────────────────────────

ShellRoot {
    id: root

    property int passed: 0
    property int failed: 0
    function check(name, cond, detail) {
        if (cond) { root.passed++; console.log("  PASS  " + name) }
        else      { root.failed++; console.log("  FAIL  " + name + (detail !== undefined ? " (" + detail + ")" : "")) }
    }

    readonly property var scr: Quickshell.screens[0]
    readonly property string mode: scr ? scr.width + "x" + scr.height : "?"

    // What the Dashboard reads from the bar it pours out of.
    QtObject {
        id: fakeBar
        property var screen: root.scr
        property int cWidth: 300
    }

    Dashboard { id: dash; anchorWindow: fakeBar }

    Component.onCompleted: {
        Popups.dashboardScreen = root.scr.name
        Popups.dashboardPage = "home"
        Popups.dashboardOpen = true
    }

    function walk(it, f) {
        if (!it) return
        f(it)
        const kids = it.children || []
        for (let i = 0; i < kids.length; i++) root.walk(kids[i], f)
    }
    function find(it, pred) {
        let hit = null
        root.walk(it, function (x) { if (!hit && pred(x)) hit = x })
        return hit
    }
    // Visible all the way up, and not faded out.
    function shown(it, stop) {
        for (let p = it; p && p !== stop; p = p.parent)
            if (!p.visible || p.opacity === 0) return false
        return true
    }
    function rectIn(it, anc) {
        const p = it.mapToItem(anc, 0, 0)
        return { x: p.x, y: p.y, w: it.width, h: it.height }
    }
    function label(t) { return "\"" + String(t.text).slice(0, 28) + "\"" }

    function measure() {
        const home = root.find(dash.contentItem, x => x.colW !== undefined && x.clockH !== undefined)
        root.check(root.mode + ": the Home page is built", home !== null)
        if (!home) return

        const elided = [], cut = []
        root.walk(home, function (t) {
            if (t.truncated === undefined || t.text === undefined || t.text === "") return
            if (!root.shown(t, null) || t.width <= 0) return
            if (t.truncated) elided.push(root.label(t))
            // Every clipping ancestor up to the page: wholly in or wholly out.
            for (let a = t.parent; a && a !== home.parent; a = a.parent) {
                if (!a.clip) continue
                const r = root.rectIn(t, a)
                const inside  = r.x >= -1 && r.y >= -1 && r.x + r.w <= a.width + 1 && r.y + r.h <= a.height + 1
                const outside = r.y + r.h <= 0 || r.y >= a.height || r.x + r.w <= 0 || r.x >= a.width
                // The player title's marquee runs sideways through its clip by
                // design; it still has to fit the clip's height.
                const fitsV = r.y >= -1 && r.y + r.h <= a.height + 1
                if (!inside && !outside && fitsV && t.parent.clip && t.parent.parent
                        && t.parent.parent.objectName === "playerTrackText")
                    continue
                if (!inside && !outside) {
                    cut.push(root.label(t) + " in " + (a.objectName || a.toString().split("(")[0])
                             + " y=" + Math.round(r.y) + " h=" + Math.round(r.h) + " of " + Math.round(a.height))
                    break
                }
            }
        })
        root.check(root.mode + ": no text on Home is elided", elided.length === 0, elided.join(", "))
        root.check(root.mode + ": no text on Home is cut by its card", cut.length === 0, cut.join("; "))

        const clockTabs = root.find(home, x => x.stackFallback !== undefined && x.stackFallback === true)
        root.check(root.mode + ": the Clock card's tabs keep their labels",
                   clockTabs && (clockTabs.hShowLabels || clockTabs.hStackLabels),
                   clockTabs ? "slot " + Math.round(clockTabs.hSlotRoom) : "not found")

        const track = root.find(home, x => x.objectName === "playerTrackText")
        root.check(root.mode + ": the player title has room", track && track.width >= 80,
                   track ? "width " + Math.round(track.width) : "not found")

        // The tiles, not only their text: a row whose tops show under the
        // last whole one is a row cut through.
        const grid = root.find(home, x => x.objectName === "quickTileGrid")
        root.check(root.mode + ": the quick settings are there", grid !== null)
        if (grid) {
            const view = grid.parent.parent      // the Flickable: contentItem, then it
            const part = []
            for (const tile of grid.children) {
                if (!tile.visible || tile.width <= 0 || tile.height <= 0) continue
                const r = root.rectIn(tile, view)
                const inside  = r.y >= -1 && r.y + r.h <= view.height + 1
                const outside = r.y + r.h <= 0 || r.y >= view.height
                if (!inside && !outside) part.push("y=" + Math.round(r.y) + " of " + Math.round(view.height))
            }
            root.check(root.mode + ": no quick-settings tile is cut through", part.length === 0, part.join(", "))
        }
    }

    Timer {
        interval: 3500; running: true
        onTriggered: {
            root.measure()
            console.log("home-fit " + root.mode + ": passed=" + root.passed + " failed=" + root.failed)
            Qt.quit()
        }
    }
}
