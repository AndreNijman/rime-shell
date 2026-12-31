//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io
import "./src"
import "./src/windows"
import "./src/bar/state"
import "./src/services"

// The dashboard of the new top bars. Staged in the shell's root and run by
// tests/run-dash-panel-test.sh, which lets the test say what plays.
ShellRoot {
    id: t
    property int passed: 0
    property int failed: 0
    function check(name, ok, got) {
        if (ok) t.passed++; else t.failed++
        console.warn((ok ? "  PASS  " : "  FAIL  ") + name + (ok || got === undefined ? "" : "  [" + got + "]"))
    }
    BarHost { id: host; screen: Quickshell.screens[0] }
    QtObject {
        id: tune
        property int    playbackState: 1
        property bool   isPlaying: true
        property string trackTitle: "Slow Light"
        property string trackArtist: "The Quiet Hours"
        property string trackArtists: "The Quiet Hours"
        property string trackArtUrl: ""
        property string identity: "Player"
        property string desktopEntry: ""
        property string dbusName: "org.mpris.MediaPlayer2.test"
        property var    metadata: ({})
        property real   length: 214
        property real   position: 71
        property bool   canControl: true
        property bool   canSeek: true
        property bool   canTogglePlaying: true
        property bool   canGoNext: true
        property bool   canGoPrevious: false
        property int    nexts: 0
        function next() { nexts++ }
        signal postTrackChanged()
    }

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

    // What travels, on every frame: where it stands on the screen, by the layout.
    property bool looking: false
    property var  seen: ({})
    function spot(o) { let x = 0, y = 0, v = 1; for (let p = o; p; p = p.parent) { x += p.x; y += p.y; v *= p.opacity; if (!p.visible) v = 0 } return { x: x, y: y, w: o.width, v: v } }
    readonly property var pairs: ({ barTime: "clock", barCover: "dashCover", barTitle: "dashTitle" })
    function flyer(k) { return k === "barTime" ? t.named("dashClockFlyer") : t.named(t.pairs[k]) }
    FrameAnimation {
        running: t.looking && t.panel !== null
        onTriggered: { if (t.slot.body.path !== "") for (const k in t.pairs) { const f = t.flyer(k); if (f) (t.seen[k] = t.seen[k] || []).push(Object.assign(t.spot(f), { dt: frameTime, low: t.slot.body.frame.y + t.slot.body.frame.h })) } }
    }
    function flight(who, k, opens) {
        const l = t.seen[k] || [], b = t.spot(host.bar.part(k)), name = who + ({ barTime: "the clock", barCover: "the cover", barTitle: "the title" })[k]
        if (l.length < 5) { t.check(name + " was seen travelling", false, l.length); return }
        const at = opens ? l[0] : l[l.length - 1], far = opens ? l[l.length - 1] : l[0], way = Math.hypot(far.x - b.x, far.y - b.y)
        t.check(name + (opens ? " leaves from" : " goes back to") + " its place in the bar", Math.hypot(at.x - b.x, at.y - b.y) < Math.max(2, way * 0.12), JSON.stringify([at, b]))
        let jump = 0
        for (let i = 1; i < l.length; i++) jump = Math.max(jump, Math.hypot(l[i].x - l[i - 1].x, l[i].y - l[i - 1].y) / Math.max(1, way) - 14 * Math.min(0.05, Math.max(l[i].dt, l[i - 1].dt)))
        t.check(name + " travels without a jump (" + l.length + " frames, " + Math.round(way) + " px)", jump < 0.12 && (way < 20 || l.filter(p => { const d = Math.hypot(p.x - b.x, p.y - b.y); return d > way * 0.1 && d < way * 0.9 }).length >= 2), jump.toFixed(2) + ": " + l.map(p => Math.round(p.x)).join(" "))
        const bare = l.filter(p => p.low < host.bar.barHeight - 7), off = Math.max(0, ...bare.map(p => Math.hypot(p.x - b.x, p.y - b.y)))
        t.check(name + " is never there twice (" + bare.length + " frames)", off < 1, off.toFixed(1))
        t.check(name + " can be seen all the way", Math.min(...l.map(p => p.v)) > 0.9, l.map(p => p.v.toFixed(1)).join(" "))
    }

    property var steps: []
    property int at: 0
    Timer { id: pause; onTriggered: {
        const step = t.at++
        try { t.steps[step]() } catch (e) { t.check("step " + step + " ran", false, e + " " + e.stack); t.finish() }
    } }
    function then(ms) { pause.interval = ms; pause.restart() }
    // The stand-in player goes before the shell does, so that nothing is told of its end while it quits.
    function finish() { BarActivity.player = null; ClockState.testPlayers = []; console.warn("dash-panel: passed=" + t.passed + " failed=" + t.failed); Qt.exit(t.failed ? 1 : 0) }
    function go(page) { IpcManager.toggleDashboard(page) }

    property var  tiles: ({})
    property real wide: 0
    Process { id: started; command: ["cat", Quickshell.env("BAR_STARTED")]; stdout: StdioCollector { id: log } }

    Component.onCompleted: {
        ClockState.testPlayers = [tune]; BarActivity.player = tune
        const list = []
        for (const style of Quickshell.env("BAR_QUICK") === "1" ? ["thaw"] : ["drift", "floe", "thaw"]) {
            const who = style + ": "
            list.push(
                () => { SettingsService.set("barStyle", style); t.then(1500) },
                () => { t.go("home"); t.then(1000) }, () => { t.go("home"); t.then(900) },
                () => { t.seen = ({}); t.looking = true; t.go("home"); t.then(1100) },
                () => {
                    t.looking = false
                    t.check(who + "Home is open", t.panel !== null && t.named("dashHome") !== null && t.panel.page === "home" && t.panel.shown)
                    for (const k in t.pairs) t.flight(who, k, true)
                    t.seen = ({}); t.looking = true; t.go("home"); t.then(900)
                },
                () => {
                    t.looking = false
                    t.check(who + "closed", t.panel === null)
                    for (const k in t.pairs) t.seen[k] = t.seen[k] || []
                    // The panel is out of reach once it is gone: what was seen last counts.
                    for (const k in t.pairs) t.flight(who, k, false)
                    t.then(100)
                })
        }
        list.push(() => { SettingsService.set("barStyle", "drift"); t.then(900) })
        for (const p of ["home", "stats", "kanban", "phone", "launcher"])
            list.push(
                () => { t.go(p); t.then(p === "home" ? 1200 : 800) },
                () => {
                    const name = { home: "dashHome", stats: "dashSystem", kanban: "dashTasks", phone: "dashPhone", launcher: "dashApps" }[p], page = t.named(name)
                    t.check(p + " opens by its own name", page !== null && page.visible && page.opacity === 1 && page.height > 150, page)
                    if (p === "home") t.wide = t.panel.width
                    t.check(p + " is as wide as the others", t.panel.width === t.wide && t.wide > 700, t.panel.width)
                    t.check(p + " is the only page to be seen", t.all(t.panel, o => /^dash(Home|System|Tasks|Phone|Apps)$/.test(o.objectName) && o.visible, []).length === 1)
                    t.then(50)
                })
        list.push(
            () => { t.check("no agents while they are switched off", !t.panel.tabs.some(x => x.key === "agents")); Popups.closeAll(); t.then(900) },
            // Search.
            // The first key of a session is lost.
            () => { t.keys("-k", "Shift_L"); t.then(400) },
            () => { t.go("launcher"); t.then(150) },
            () => {
                const f = t.named("appSearch")
                t.check("the search has the keys at once", f !== null && f.activeFocus, f)
                t.then(900)
            },
            () => {
                const g = t.named("appGrid")
                t.check("every app has a tile", g.count >= 10, g.count)
                t.keys("c"); t.then(700)
            },
            () => {
                t.check("what is typed arrives", t.named("appSearch").text === "c", t.named("appSearch").text)
                t.tiles = {}
                for (const o of t.all(t.panel, o => /^app:C/.test(o.objectName), [])) t.tiles[o.objectName] = o
                t.check("and finds apps", Object.keys(t.tiles).length >= 5, Object.keys(t.tiles))
                t.keys("a"); t.then(700)
            },
            () => {
                const now = t.all(t.panel, o => /^app:Ca/.test(o.objectName), [])
                t.check("the apps that stay keep their tiles", now.length >= 3 && now.every(o => t.tiles[o.objectName] === o), now.map(o => o.objectName + (t.tiles[o.objectName] === o)))
                t.keys("-k", "Escape"); t.then(500)
            },
            () => {
                t.check("Escape empties the field first", t.named("appSearch").text === "" && Popups.dashboardOpen)
                t.keys("zeb", "-s", "500", "-k", "Return"); t.then(1600)
            },
            () => { started.running = true; t.then(400) },
            () => {
                t.check("Enter starts the app", log.text.trim() === "Zebra", log.text)
                t.check("and closes the dashboard", !Popups.dashboardOpen && t.panel === null)
                t.check("closed, nobody searches", SearchService.refCount === 0, SearchService.refCount)
                t.go("home"); t.then(1100)
            },
            // The cards.
            () => {
                const c = t.all(t.panel, o => o.objectName === "playPause", [])[0]
                c.activated()
                t.check("the player's button is the player's", tune.isPlaying === false)
                tune.isPlaying = true
                t.named("timerMore").activated(); t.then(300)
            },
            () => {
                const five = t.all(t.panel, o => o.text === "5 min" && o.visible && o.activated !== undefined, [])[0]
                five.activated(); t.then(1400)
            },
            () => {
                t.check("a timer runs, beside the clock too", ClockState.timerRunning && ClockState.timerLeft < 300 && ClockState.timerLeft > 295 && BarActivity.first === "timer", ClockState.timerLeft)
                t.named("wholeMonth").activated(); t.then(400)
            },
            () => {
                t.check("the month opens in its card", t.all(t.panel, o => o.objectName === "" && o.number !== undefined && o.visible && o.width > 0, []).length === 42)
                t.keep = t.all(t.panel, o => o.filteredPlayers !== undefined, [])[0]
                Popups.closeAll(); t.then(1000)
            },
            () => {
                t.check("closed, no window, no view of the clock", !t.win.alive && ClockTimers.refCount === 0, ClockTimers.refCount)
                t.check("the player has its place in the song", t.keep !== null && t.keep._pos > 0)
                t.pos = t.keep._pos; t.then(2300)
            },
            () => {
                t.check("closed, the player does not count", t.keep._pos === t.pos, t.keep._pos)
                SettingsService.set("barStyle", "classic"); t.then(1500)
            },
            () => {
                t.check("the timer goes on without any card, and with the classic bar", ClockState.timerRunning && ClockState.timerLeft < 296, ClockState.timerLeft)
                t.finish()
            })
        t.steps = list
        t.then(2000)
    }
    property var  keep: null
    property real pos: 0
}
