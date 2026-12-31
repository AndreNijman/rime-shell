import Quickshell
import QtQuick
import "./src"
import "./src/services"
import "./src/windows"
import "./src/bar/state"

// What stands beside the clock in the new bars, and the levels in its plate.
// Run by tests/run-bar-activity-test.sh, which lets the test say what is going
// on instead of the services.
ShellRoot {
    id: t
    property int passed: 0
    property int failed: 0
    function check(name, ok, got) {
        if (ok) t.passed++; else t.failed++
        console.warn((ok ? "  PASS  " : "  FAIL  ") + name + (ok ? "" : "  [" + got + "]"))
    }
    BarHost { id: host; screen: Quickshell.screens[0] }
    QtObject {
        id: tune
        property int playbackState: 1      // MprisPlaybackState.Playing
        property string trackTitle: "A long enough title to be cut off somewhere"
        property string trackArtist: "Somebody"
        property string trackArtUrl: ""
        property string identity: "Player"
        signal postTrackChanged()
    }

    component Note: QtObject {
        property bool tracked: true
        property string summary: "Mira"
        property string body: "Are you joining the call at twelve? I moved it to the big room."
        property string appName: "Messages"
        property string appIcon: ""
        property string desktopEntry: ""
        property int urgency: 1
        property var actions: []
        property bool hasInlineReply: true
        property string inlineReplyPlaceholder: ""
        signal closed()
    }
    Note { id: one }
    Note { id: two; summary: "Second" }
    function tell(n) { NotificationService.lastToast = n; NotificationService.notificationAdded(n) }

    // Every frame of a message.
    property bool watching: false
    property var  drops: []
    FrameAnimation {
        running: t.watching
        onTriggered: { const m = host.bar.message; if (m) { const f = m.body.frame; t.drops.push({ off: Math.abs((f.l + f.r) / 2 - host.bar.width / 2), h: f.h, alive: m.body.alive }) } }
    }

    function all(o, pred, out) {
        if (!o) return out
        if (pred(o)) out.push(o)
        for (const c of o.children || []) t.all(c, pred, out)
        return out
    }
    function named(n) { return t.all(host.bar.contentItem, o => o.objectName === n, [])[0] || null }
    function plates() { return t.named("barPlates").parent }
    function resting() { const p = t.plates(); return !p._clock.running && !p._left.running && !p._right.running && !p._tall.running }

    // Every frame of a change.
    property bool looking: false
    property var  seen: []
    FrameAnimation {
        running: t.looking
        onTriggered: {
            const p = t.plates(), g = p.group, c = t.named("barLevelClip"), l = t.named("barLevel"), clock = t.named("barTime")
            t.seen.push({
                off: Math.abs((g.x0 + g.x3) / 2 - host.bar.width / 2), wide: g.x3 - g.x0,
                over: !c.visible ? 0 : c.clip ? Math.max(g.x1 - c.x, c.x + c.width - g.x2) : 999,
                out: Math.max(g.x1 - clock.parent.mapToItem(null, 0, 0).x, clock.parent.mapToItem(null, clock.parent.width, 0).x - g.x2),
                bare: t.named("barMiddleShade").visible ? (g.x3 - g.x0) - 0.6 * t.named("barMiddleShade").width : 0,
                both: Math.min(l.opacity, clock.opacity)
            })
        }
    }
    function look() { t.seen = []; t.looking = true }
    function looked(name, moves) {
        t.looking = false
        const top = k => Math.max(...t.seen.map(f => f[k]))
        const widths = new Set(t.seen.map(f => Math.round(f.wide))).size
        t.check(name + ": centred on every frame", t.seen.length > 5 && top("off") <= 1, t.seen.length + " frames, " + top("off"))
        t.check(name + ": the level stays inside its plate", top("over") <= 1, top("over"))
        t.check(name + ": on the wallpaper, all of it stays on the shade", top("bare") <= 1, top("bare"))
        t.check(name + ": the time and the date stay inside theirs", top("out") <= 1, top("out"))
        t.check(name + ": the time and the level are never up together", top("both") < 0.02, top("both"))
        t.check(name + (moves ? ": the plates move there" : ": no movement"), moves ? widths > 5 : widths <= 2, widths + " widths")
    }

    property var steps: []
    property int at: 0
    Timer {
        id: pause
        onTriggered: {
            const n = t.at++
            try { t.steps[n]() } catch (e) { t.check("step " + n + " ran", false, e); t.finish() }
        }
    }
    function then(ms) { pause.interval = ms; pause.restart() }
    function finish() { console.warn("bar-activity: passed=" + t.passed + " failed=" + t.failed); Qt.exit(t.failed ? 1 : 0) }

    function style(s) {
        const name = s
        return [
            () => { SettingsService.set("barStyle", s); t.then(1200) },
            () => {
                t.check(name + ": nothing going on, only the clock", t.plates().group.plates.length === 1 && !t.named("barLeftPlate").visible && !t.named("barRightPlate").visible,
                        t.plates().group.plates.map(p => p.id).join())
                t.look(); BarActivity.player = tune; t.then(1300)
            },
            () => {
                t.looked(name + ", music", true)
                const m = t.named("barMusic"), side = t.named("barLeftPlate")
                t.check(name + ": the music is on the left, whole, in its plate", side.visible && m.title === tune.trackTitle && m.x >= 0 && m.x + m.width <= side.width + 0.5, m.x + "+" + m.width + " in " + side.width)
                t.check(name + ": the bars ask for the sound", CavaService.centerWants)
                tune.playbackState = 2; t.then(200)
            },
            () => {
                t.check(name + ": paused, they do not", !CavaService.centerWants)
                tune.playbackState = 1
                ClockState.swDisplay = "00:07"; ClockState.swStarted = ClockState.swRunning = true
                t.look(); t.then(1300)
            },
            () => {
                t.looked(name + ", stopwatch", true)
                t.check(name + ": the stopwatch is on the right", t.named("barDoing").what === "stopwatch" && t.named("barDoing").text === "00:07" && BarActivity.others === 0, t.named("barDoing").what)
                ClockState.swStarted = false; ClockState.swDisplay = "00:00"; t.then(1000)
            },
            () => {
                ClockState.swStarted = true; t.then(200)
            },
            () => {
                t.check(name + ": started again, it does not show the last one's time", t.named("barDoing").text === "00:00", t.named("barDoing").text)
                ClockState.timerLeft = 300; ClockState.timerDisplay = "05:00"; ClockState.timerStarted = ClockState.timerRunning = true
                BarActivity.updating = true; ScreenRecService.recording = true
                PushToTalkService.indicatorLabel = "Typing"; TouchpadService.live = true
                t.then(1300)
            },
            () => {
                t.check(name + ": of six the recording is shown, five are dots", t.named("barDoing").what === "record" && BarActivity.others === 5, t.named("barDoing").what + " " + BarActivity.others)
                t.check(name + ": in order of importance", BarActivity.doing.join() === "record,update,timer,stopwatch,voice,touchpad", BarActivity.doing.join())
                ClockState.timerLeft = 20; t.then(700)
            },
            () => {
                t.check(name + ": a timer's last seconds come first", t.named("barDoing").what === "timer", t.named("barDoing").what)
                PushToTalkService.micOpen = true; t.then(700)
            },
            () => {
                t.check(name + ": an open microphone before all", t.named("barDoing").what === "voice" && t.named("barDoing").opacity === 1, t.named("barDoing").what)
                t.check(name + ": each says what it is", t.named("barDoing").Accessible.name.length > 3 && t.named("barMusic").Accessible.name.indexOf("Somebody") > 0)
                PushToTalkService.micOpen = false; PushToTalkService.indicatorLabel = ""; TouchpadService.live = false
                BarActivity.updating = false; ScreenRecService.recording = false
                ClockState.swStarted = ClockState.swRunning = false; ClockState.swDisplay = "00:00"
                ClockState.timerStarted = ClockState.timerRunning = false
                t.then(1300)
            },
            () => {
                t.check(name + ": what leaves goes on saying what it said", t.named("barDoing").text === "Typing", t.named("barDoing").text)
                t.check(name + ": all of it at rest", t.resting())
                t.look(); OsdState._trigger("volume", 0.64, false, "", "64%"); t.then(1000)
            },
            () => {
                t.looked(name + ", level", true)
                const g = t.plates().group
                t.check(name + ": the level is up, 330 wide", Math.abs(t.named("barLevelClip").width - host.bar.theme.px(330)) < 1 && t.named("barLevel").opacity === 1, g.x2 - g.x1)
                t.then(1500)
            },
            () => {
                t.check(name + ": and gone again by itself", !OsdState.showing && t.named("barTime").opacity === 1 && !t.named("barLevelClip").visible)
                t.drops = []; t.watching = true; t.tell(one); t.then(1500)
            },
            () => {
                const m = host.bar.message, f = m ? m.body.frame : null, k = host.bar.theme.scale
                t.check(name + ": a message grows out of the clock's plate", m && m.toast.current === one && Math.abs(f.r - f.l - 440 * k) < 1 && f.h > 100 * k && f.y === host.bar.style.y * k && !m.body.moving, JSON.stringify(f))
                const copy = t.all(m.contentItem, o => o.objectName === "barMusic", [])[0], here = t.named("barMusic")
                t.check(name + ": the plates' contents start out on the very pixels they stood on", copy && Math.abs(copy.mapToItem(null, 0, 0).x - here.mapToItem(null, 0, 0).x) < 0.01, copy)
                t.check(name + ": it says who and what, and can be answered", t.all(m.contentItem, o => o.text === "Reply" && o.visible, []).length > 0 && t.all(m.contentItem, o => o.Accessible && o.Accessible.name === "Messages. Mira. " + one.body, []).length === 1)
                t.check(name + ": meanwhile a level is told below it", !OsdState.inNotch && Popups.barReach >= f.y + f.h - 1, Popups.barReach + " " + JSON.stringify(f))
                t.tell(two); t.then(200)
            },
            () => {
                t.check(name + ": the next one waits", host.bar.message.toast.current === one && host.bar.message.toast.queue.length === 1)
                host.bar.message.toast.startDismiss(); t.then(2200)
            },
            () => {
                const live = t.drops.filter(d => d.alive), grew = live.filter(d => d.h > 45 && d.h < 100).length
                t.check(name + ": the message stays centred, and grows and folds frame by frame", grew >= 4 && Math.max(...live.map(d => d.off)) <= 1, grew + " " + Math.max(...live.map(d => d.off)))
                t.check(name + ": then the next one comes", host.bar.message.toast.current === two && host.bar.message.toast.showing)
                host.bar.message.toast.startDismiss(); t.then(1200)
            },
            () => {
                t.watching = false
                const m = host.bar.message
                t.check(name + ": gone, nothing is left of it and nothing runs", !m.body.alive && !m.body.moving && m.height <= 2 && Popups.barReach === 0 && OsdState.inNotch, m.height + " " + Popups.barReach)
                t.look(); BarActivity.player = null; ClockState.swStarted = ClockState.swRunning = false; t.then(1300)
            },
            () => {
                t.looked(name + ", all over", true)
                t.check(name + ": only the clock is left, nothing runs", t.plates().group.plates.length === 1 && t.resting() && !CavaService.centerWants, t.plates().group.plates.length)
                t.then(50)
            }
        ]
    }
    Component.onCompleted: {
        const quick = Quickshell.env("BAR_QUICK")
        t.steps = [...(quick ? t.style(quick) : [...t.style("drift"), ...t.style("floe"), ...t.style("thaw")]),
            () => { SettingsService.set("reduceMotion", true); t.then(500) },
            () => { t.look(); BarActivity.player = tune; t.then(600) },
            () => {
                t.looked("reduced motion, music", false)
                t.check("reduced motion: the music is there all the same", t.named("barLeftPlate").visible)
                t.look(); OsdState._trigger("volume", 0.3, false, "", "30%"); t.then(900)
            },
            () => { t.looked("reduced motion, level", false); BarActivity.player = null; t.then(100) },
            () => { t.finish() }
        ]
        t.then(1500)
    }
}
