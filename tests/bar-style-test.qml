import Quickshell
import QtQuick
import "./src"
import "./src/services"
import "./src/nexus"
import "./src/windows"
import "./src/popups"

// The top bar's four styles on a real output: BarHost swaps the bars, the
// palette and the frame go with them, and each new style at rest is where and
// as big as it should be. Run via tests/run-bar-style-test.sh.
ShellRoot {
    id: t
    readonly property var _pages: NexusState     // compiled first, as in the Shell
    readonly property string pictures: Quickshell.env("BS_PICTURES")

    property int passed: 0
    property int failed: 0
    function check(name, cond, detail) {
        if (cond) { t.passed++; console.warn("  PASS  " + name) }
        else { t.failed++; console.warn("  FAIL  " + name + (detail !== undefined ? "  [" + detail + "]" : "")) }
    }

    BarHost { id: host; screen: Quickshell.screens[0] }
    // Built once, under the first bar, as in the Shell: it has to follow the swap.
    RightPanel { id: panel; anchorWindow: host.bar }
    Border  { id: frame; screen: Quickshell.screens[0]; edge: "bottom" }

    function all(obj, pred, out) {
        if (!obj) return out
        if (pred(obj)) out.push(obj)
        for (const c of obj.children || []) t.all(c, pred, out)
        return out
    }
    function named(name) { return t.all(host.bar.contentItem, o => o.objectName === name, [])[0] || null }
    function buttons() { return t.all(host.bar.contentItem, o => o.minWidth !== undefined && o.ink !== undefined && t.seen(o), []) }
    function seen(o) { for (let p = o; p; p = p.parent) if (!p.visible) return false; return o.width > 0 }
    readonly property bool classicUp: host.bar !== null && host.bar.osdHere !== undefined
    readonly property bool newUp: host.bar !== null && host.bar.barHeight !== undefined
    function hex(c) { return String(c).toLowerCase() }

    // The group's middle against the output's, looked at on every frame.
    property real worst: 0
    property int  looks: 0
    property bool looking: false
    FrameAnimation {
        running: t.looking
        onTriggered: {
            const p = t.named("barPlates")
            if (!p) return
            const g = p.parent.group
            t.worst = Math.max(t.worst, Math.abs((g.x0 + g.x3) / 2 - host.bar.width / 2))
            t.looks++
        }
    }

    // The line under the workspace you are on, on every frame of one switch.
    property var line: []
    property bool lining: false
    FrameAnimation {
        running: t.lining
        onTriggered: { const m = t.named("barHere"); if (m) t.line.push([m.x, m.x + m.width]) }
    }
    function switchTo(i) { t.line = []; t.lining = true; CompositorService.focusWorkspace(CompositorService.workspaces[i].ref) }
    function stretched(what, front) {
        t.lining = false
        const a = t.line[0], z = t.line[t.line.length - 1], back = 1 - front
        const go = (l, e) => Math.abs(l[e] - a[e])
        const led = t.line.every(l => go(l, front) >= go(l, back) - 0.6)
        const long = Math.max(...t.line.map(l => l[1] - l[0]))
        t.check("the line stretches " + what + ", front edge first, and ends short", go(z, front) > 60 && led && long > 30 && Math.abs(z[1] - z[0] - 12) < 1,
                "moved " + go(z, front) + ", led " + led + ", longest " + long + ", at rest " + (z[1] - z[0]))
    }

    function shades(it, out) {
        for (const c of it.children) { if (c.judgement !== undefined && c.painted !== undefined && c.visible) out.push(c); t.shades(c, out) }
        return out
    }

    property var steps: []
    property int at: 0
    Timer { id: pause; onTriggered: {
        const step = t.at++
        try { t.steps[step]() } catch (e) {   // a step that cannot run has failed, and says so
            t.check("step " + step + " ran", false, e)
            t.finish()
        }
    } }
    function finish() {
        console.warn("bar-style: passed=" + t.passed + " failed=" + t.failed)
        Qt.exit(t.failed ? 1 : 0)
    }
    function then(ms) { pause.interval = ms; pause.restart() }
    function style(name) { SettingsService.set("barStyle", name) }

    property string wasBg: ""
    function resting(name) {
        t.check(name + ": the new bar is up, and the only one", t.newUp && !t.classicUp)
        t.check(name + ": the palette follows the user's theme", t.hex(Theme.background) === t.wasBg, Theme.background + " vs " + t.wasBg)
        t.check(name + ": no frame round the screen", !frame.visible)
        t.check(name + ": windows start under the 36 px bar", host.bar.exclusiveZone === host.bar.theme.px(36), host.bar.exclusiveZone)
        const c = t.named("barClock"), mid = c.mapToItem(null, c.width / 2, 0).x
        t.check(name + ": the clock, alone, is in the middle", Math.abs(mid - host.bar.width / 2) <= 1, mid)
        t.check(name + ": plates only where the style has them", t.named("barPlates").visible === (name !== "thaw"))
        const bs = t.buttons(), min = host.bar.theme.px(32), tall = host.bar.theme.px(36)
        const small = bs.filter(b => b.width < min || b.height < tall)
        t.check(name + ": all " + bs.length + " targets are at least 32 wide and the bar tall", bs.length >= 6 && small.length === 0, small.map(b => b.label + " " + b.width + "x" + b.height).join())
        const shades = t.shades(host.bar.contentItem, [])
        t.check(name + ": each shade on screen is the one its picture asks for (" + shades.length + ")", shades.length === (name === "thaw" ? 3 : 2) && shades.every(c => c.painted === c.judgement), shades.map(c => c.side + JSON.stringify(c.painted)).join())
        const dumb = bs.filter(b => !b.Accessible.name)
        t.check(name + ": every one says what it is", dumb.length === 0, dumb.length)
        // What is painted and clickable is inside the output, and the sides
        // stay clear of the middle.
        const l = t.named("barLeft"), r = t.named("barRight"), g = t.named("barPlates").parent.group
        t.check(name + ": the sides stay clear of the plates", l.x + l.width < g.x0 && r.x > g.x3 && r.x + r.width <= host.bar.width)
    }

    Component.onCompleted: {
        t.steps = [
            () => {
                t.check("nothing chosen: a black background", t.hex(Theme.background) === "#000000", Theme.background)
                Theme.setCustomColor("background", "#203040")   // one that tells the user's palette from a fixed black one
                t.wasBg = t.hex(Theme.background)
                t.check("nothing chosen: the Drift bar, and no frame",
                        SettingsService.barStyle === "drift" && t.newUp && !t.classicUp && !frame.visible, SettingsService.barStyle)
                t.style("classic"); t.then(900)
            },
            () => {
                t.check("the legacy bar: three notches, its palette and the frame",
                        t.classicUp && !t.newUp && t.wasBg === "#203040" && frame.visible, t.wasBg)
                t.style("nonsense")
                t.check("a style that does not exist is Drift", SettingsService.barStyle === "drift", SettingsService.barStyle)
                t.then(900)
            },
            () => { t.resting("drift"); t.style("floe"); t.then(900) },
            () => { t.resting("floe"); t.style("thaw"); t.then(900) },
            () => { t.resting("thaw"); t.style("drift"); t.then(900) },
            () => {
                // Its width changes: the middle stays.
                t.looking = true
                SettingsService.set("clockSeconds", true); t.then(250)
            },
            () => { SettingsService.set("clockSeconds", false); t.then(700) },
            () => {
                t.looking = false
                t.check("the group stays centred while it changes (" + t.looks + " frames, worst " + t.worst.toFixed(3) + " px)", t.looks > 8 && t.worst <= 1, t.worst)
                t.switchTo(3); t.then(1300)
            },
            () => { t.stretched("onwards", 1); t.switchTo(0); t.then(1300) },
            () => {
                t.stretched("back", 0)
                WallpaperService.currentWall = t.pictures + "/white.png"; t.then(900)
            },
            () => {
                t.check("on a white wallpaper both sides write black", host.bar && t.hex(t.named("barLeft").ink) === "#080808" && t.hex(t.named("barRight").ink) === "#080808", t.named("barLeft").ink)
                WallpaperService.currentWall = t.pictures + "/half.png"; t.then(900)
            },
            () => {
                t.check("each side has its own ink", t.hex(t.named("barLeft").ink) === "#ffffff" && t.hex(t.named("barRight").ink) === "#080808", t.named("barLeft").ink + " " + t.named("barRight").ink)
                // …and no still made of it either (the Shell's own start may have left one).
                Quickshell.execDetached(["rm", "-f", Quickshell.env("HOME") + "/.curr_wall_static.jpg"]); t.then(300)
            },
            () => {
                WallpaperService.currentWall = t.pictures + "/none.png"; t.then(1200)
            },
            () => {
                t.check("a wallpaper that cannot be read: white, not a crash", t.hex(t.named("barLeft").ink) === "#ffffff" && t.hex(t.named("barRight").ink) === "#ffffff", t.named("barLeft").ink + " " + t.named("barRight").ink)
                // Each icon opens its panel and closes it again.
                const flags = { barMark: "archMenuOpen", barNetwork: "networkOpen", barSound: "audioOpen", barBell: "notificationsOpen", barQuick: "quickOpen", barClock: "dashboardOpen" }
                for (const n in flags) {
                    t.named(n).activated(); const up = Popups[flags[n]]
                    t.named(n).activated()
                    t.check(n + " opens its panel and closes it", up && !Popups[flags[n]], up + " " + Popups[flags[n]])
                }
                Popups.networkOpen = true; t.then(1200)
            },
            () => {
                const s = host.bar.panels ? host.bar.panels.slots.find(x => x.kind === "right") : null
                const copy = host.bar.panels ? t.all(host.bar.panels.contentItem, o => o.objectName === "barBell" && o.visible, [])[0] : null
                t.check("a panel really comes up under the new bar", s && s.panel !== null && s.panel.key === "wifi" && s.body.frame.h > 100 && !s.body.moving, s ? s.body.frame.h : "no slot")
                t.check("the icons over its black are white", !!copy && t.hex(copy.ink) === t.hex(Theme.textPrimary), copy ? copy.ink : "no copy")
                Popups.closeAll()
                ShellState.focusMode = true; t.then(900)
            },
            () => {
                t.check("focus mode: the bar steps aside and gives its room back", host.bar.exclusiveZone === 0 && !t.seen(t.named("barLeft")))
                ShellState.focusMode = false
                t.style("classic"); t.then(900)
            },
            () => {
                t.check("back to classic: its bar, its palette and the frame", t.classicUp && t.hex(Theme.background) === t.wasBg && frame.visible, Theme.background)
                Popups.networkOpen = true; t.then(1000)
            },
            () => {
                t.check("classic's right panel follows the bar back", host.bar.rightLife.progress > 0.99 && panel.visible && panel.pane === "network", host.bar.rightLife.progress)
                Popups.closeAll()
                t.finish()
            }
        ]
        t.then(2500)
    }
}
