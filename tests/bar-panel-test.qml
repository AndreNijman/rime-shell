//@ pragma UseQApplication
import QtQuick
import Quickshell
import "./src"
import "./src/windows"
import "./src/bar/state"
import "./src/popups"
import "./src/services"
import "./src/components/controls"

// Every panel of the new top bar, in the three styles. Staged in the shell's
// root and run by tests/run-bar-panel-test.sh.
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
    function slot(kind) { return t.win.slots.find(s => s.kind === kind) }
    function all(obj, pred, out) {
        if (!obj) return out
        if (pred(obj)) out.push(obj)
        for (const c of obj.children || []) t.all(c, pred, out)
        return out
    }
    // The flag that opens each panel; one without a flag of its own has its key.
    readonly property var flags: ({ quick: "quickOpen", sound: "audioOpen", battery: "batteryOpen", notifications: "notificationsOpen",
                                    menu: "archMenuOpen", dashboard: "dashboardOpen", wallpaper: "wallpaperOpen", clipboard: "clipboardOpen",
                                    overview: "overviewOpen", desktop: "contextMenuOpen", shortcuts: "cheatSheetOpen" })
    function open(key) {
        Popups.closeAll()
        if (["wifi", "bluetooth", "vpn", "hotspot"].includes(key)) { Popups.networkPage = key; Popups.networkOpen = true }
        else if (t.flags[key]) Popups[t.flags[key]] = true
        else Popups.barPanel = key
    }

    // Every frame of one movement.
    property var frames: []
    property bool looking: false
    property var seen: null
    property var sizes: []
    FrameAnimation {
        running: t.looking && t.seen !== null
        onTriggered: {
            const f = t.seen.body.frame, v = t.all(t.seen, o => o.objectName === "barReveal", [])[0], p = t.seen.panel
            // The parts are cut by the outline, and by nothing inside it.
            const whole = !p || v.x <= p.x && v.y <= p.y && v.x + v.width >= p.x + p.width && v.y + v.height >= p.y + p.fullHeight
            t.frames.push({ l: f.l, r: f.r, y: f.y, h: f.h, dh: f.dh, dt: frameTime, moving: t.seen.body.moving, cut: v.layer.enabled, whole: whole, full: v.opacity })
        }
    }

    property var steps: []
    property int at: 0
    Timer { id: pause; onTriggered: {
        const step = t.at++
        try { t.steps[step]() } catch (e) { t.check("step " + step + " ran", false, e); t.finish() }
    } }
    function then(ms) { pause.interval = ms; pause.restart() }
    function finish() {
        console.warn("bar-panel: passed=" + t.passed + " failed=" + t.failed)
        Qt.exit(t.failed ? 1 : 0)
    }

    function one(style, key) {
        const def = BarState.panels[key], who = style + ", " + key + ": "
        return [
            () => { t.frames = []; t.open(key); t.seen = t.win ? t.slot(def.kind) : null; t.looking = true; t.then(1300) },
            () => {
                const s = t.slot(def.kind), b = s.body, p = s.panel, W = host.bar.width
                t.looking = false
                t.check(who + "it is open, and says what it is", p !== null && p.key === key && p.shown && p.visible && p.Accessible.name !== "", p)
                const f = b.frame, r = b.rest
                t.check(who + "at rest where it belongs, inside the output, and painted", b.path !== "" && r.h > 100 && r.r - r.l > 100 && !b.moving && Math.abs(f.h - r.h) < 0.5 && Math.abs(f.l - r.l) < 0.5
                        && p.x >= -0.5 && p.x + p.width <= W + 0.5 && f.y + f.h <= t.win.height, JSON.stringify([f, r]))
                t.check(who + "nothing runs once it is there", p.clock >= 90 && !b.moving, p.clock)
                t.check(who + "it has the keyboard", p.activeFocus)
                const n = p.targets().length
                if (n > 1) {
                    p.step(0, 1); const first = p.targets().findIndex(c => c.activeFocus)
                    const moved = p.step(0, 1) || p.step(1, 0), next = p.targets().findIndex(c => c.activeFocus)
                    t.check(who + "the arrows go in and move on (" + n + " things to press)", first >= 0 && moved && next >= 0 && next !== first, first + " " + next)
                }
                const cuts = t.frames.filter(c => c.moving)
                t.check(who + "moving, its parts are cut by the outline alone; at rest there is no layer", cuts.length > 3 && cuts.every(c => c.cut && c.whole)
                        && !t.all(s, o => o.objectName === "barReveal", [])[0].layer.enabled, cuts.filter(c => !c.cut).length + " uncut, " + cuts.filter(c => !c.whole).length + " short, of " + cuts.length)
                t.check(who + "it is not faded in on top of its parts' own arrival", cuts.length > 3 && cuts.every(c => c.full === 1), cuts.slice(0, 12).map(c => c.full.toFixed(1)).join(" "))
                const dumb = p.targets().filter(c => !c.Accessible.name && !(c.echoMode === TextInput.Password && c.Accessible.description))   // Qt gives a password field no name
                t.check(who + "everything to press says what it is", dumb.length === 0, dumb.join())
                if (t.frames.length > 3) {
                    let jump = 0
                    for (let i = 1; i < t.frames.length; i++) {
                        const a = t.frames[i - 1], c = t.frames[i]
                        jump = Math.max(jump, Math.abs(c.h - a.h) - Math.max(Math.abs(a.dh), Math.abs(c.dh)) * Math.min(0.05, Math.max(a.dt, c.dt)) * 1.3)
                    }
                    t.check(who + "it grew, frame by frame (" + t.frames.length + ")", t.frames.filter(c => c.h > 20 && c.h < r.h - 20).length >= 3 && jump < 12, jump.toFixed(2) + " of " + r.h + ": " + t.frames.slice(0, 40).map(c => Math.round(c.h)).join(" "))
                }
                // The white copy of the icons.
                if (def.kind === "right" || def.kind === "left") {
                    const name = "bar" + (def.kind === "right" ? "Bell" : "Mark")
                    const a = t.all(host.bar.contentItem, o => o.objectName === name, [])[0], c = t.all(t.win.contentItem, o => o.objectName === name && o.visible, [])[0]
                    if (host.bar.style.y === 0) {
                        const p1 = a.mapToItem(null, 0, 0), p2 = c ? c.mapToItem(null, 0, 0) : null
                        t.check(who + "the white icons stand on the pixels of the ones they copy", p2 !== null && p1.x === p2.x && p1.y === p2.y && a.width === c.width, p1 + " " + p2)
                    } else t.check(who + "floating, it leaves the bar alone", c === undefined && f.y > host.bar.barHeight)
                }
                Popups.closeAll(); t.then(def.kind === "card" ? 1500 : 900)
            },
            () => {
                const s = t.slot(def.kind)
                t.check(who + "closed, it is gone and nothing runs", !t.win.alive && s.panel === null && !s.body.moving && t.win.width <= 2, t.win.width)
                t.then(50)
            }
        ]
    }

    Component.onCompleted: {
        const list = [() => { SettingsService.set("barStyle", "classic"); t.then(900) }, () => {
            t.check("with Classic there are no panels of the new bar", Object.keys(Popups.barPanels).length === 0)
            SettingsService.set("barStyle", "drift"); t.then(1200)
        }]
        // One that takes no keyboard (the window switcher) has a suite of its own.
        // Mutants run with BAR_QUICK and only need `quick` to check the shared body/slot/IPC rules;
        // the shipped tree checks every panel in all three styles.
        const allKeys = Object.keys(BarState.panels).filter(k => BarState.panels[k].keys !== false)
        const keys = Quickshell.env("BAR_QUICK") ? ["quick"] : allKeys
        for (const style of Quickshell.env("BAR_QUICK") ? [Quickshell.env("BAR_QUICK")] : ["drift", "floe", "thaw"]) {
            list.push(() => { SettingsService.set("barStyle", style); t.then(500) })
            // The first open builds the window; what it looks like comes after.
            list.push(() => { t.open(keys[0]); t.then(900) }, () => { Popups.closeAll(); t.then(900) })
            for (const key of keys) list.push(...t.one(style, key))
            list.push(() => {
                // For a screen reader: every item of the bar has a name and can be pressed.
                const items = t.all(host.bar.contentItem, o => o.activated !== undefined && o.visible && o.interactive, [])
                const dumb = items.filter(o => !o.Accessible.name || o.Accessible.role !== Accessible.Button || o.Accessible.ignored)
                t.check(style + ": all " + items.length + " items of the bar say what they are and are buttons", items.length >= 6 && dumb.length === 0, dumb.map(o => o.objectName + "=" + o.Accessible.name).join())
                t.then(50)
            })
        }
        // A route from a shortcut to each of them, whatever opens it otherwise.
        for (const key of keys) list.push(
            () => { t.check(key + ": a shortcut can open it", IpcManager.bar.toggle(key) === "open"); t.then(500) },
            () => { t.check(key + ": and close it", BarState.key === key && IpcManager.bar.toggle(key) === "closed" && BarState.key === "", BarState.key); t.then(700) })
        list.push(() => { t.check("a name that is no panel opens nothing", IpcManager.bar.toggle("nonsense").startsWith("no panel") && !Popups.anyOpen); t.then(50) })
        list.push(
            () => { t.frames = []; t.seen = t.slot("right"); t.looking = true; t.open("quick"); t.then(170) },
            () => { Popups.closeAll(); t.then(90) },
            () => { t.open("quick"); t.then(1100) },
            () => {
                t.looking = false
                // No frame goes further than its fastest speed takes it.
                let jump = 0
                const fast = Math.max(...t.frames.map(c => Math.abs(c.dh)))
                for (let i = 1; i < t.frames.length; i++) jump = Math.max(jump, Math.abs(t.frames[i].h - t.frames[i - 1].h) - fast * Math.min(0.05, Math.max(t.frames[i].dt, t.frames[i - 1].dt)) * 1.2)
                t.check("closed and opened again half way, it turns round without a jump", jump < 12 && t.slot("right").body.frame.h > 300, jump.toFixed(1) + ": " + t.frames.slice(0, 60).map(c => Math.round(c.h) + "/" + Math.round(c.dh) + "/" + Math.round(c.dt * 1000)).join(" "))
                t.check("today's own popup does not come up as well", old.quickControl === null)
                t.then(50)      // then real keys, through the compositor
            },
            () => {
                // Shorter while open: what is below stays until the body has passed it.
                const p = t.slot("right").panel, tall = p.fullHeight
                p.maxHeight = tall - 150
                t.sizes = [tall, t.all(t.slot("right"), o => o.objectName === "barReveal", [])[0].height, p.fullHeight]; t.then(900)
            },
            () => {
                const p = t.slot("right").panel, v = t.all(t.slot("right"), o => o.objectName === "barReveal", [])[0]
                t.check("a panel that gets shorter is covered by the body, not cut off", Math.abs(t.sizes[1] - t.sizes[0]) <= 1 && t.sizes[2] < t.sizes[0] - 100 && Math.abs(v.height - p.fullHeight) <= 1, t.sizes.join() + " " + v.height)
                Quickshell.execDetached([Quickshell.env("BAR_WTYPE"), "-s", "300", "-k", "Down"]); t.then(900)
            },
            () => {
                t.check("the arrow key gets in from outside", t.slot("right").panel.targets().some(c => c.activeFocus), t.slot("right").panel.activeFocus + " " + t.slot("right").Window.activeFocusItem)
                Quickshell.execDetached([Quickshell.env("BAR_WTYPE"), "-s", "300", "-k", "Escape"]); t.then(1300)
            },
            () => {
                t.check("Escape closes it", !Popups.anyOpen && !t.win.alive)
                Popups.closeAll(); t.then(100)
            },
            () => {
                SettingsService.set("barStyle", "classic"); t.then(900)
            },
            () => { Popups.quickOpen = true; t.then(900) },
            () => {
                t.check("back on Classic, its own popup opens", Object.keys(Popups.barPanels).length === 0 && old.quickControl !== null)
                Popups.closeAll(); t.finish()
            })
        t.steps = list
        t.then(2000)
    }
}
