//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import "./src"
import "./src/windows"
import "./src/bar/state"
import "./src/services"
import "./src/nexus"

// Sound, battery and notifications in the new top bar. Staged in the shell's
// root and run by tests/run-right-panels-test.sh, which starts a private
// PipeWire, UPower and rimed.
ShellRoot {
    id: t
    property int passed: 0
    property int failed: 0
    function check(name, ok, got) {
        if (ok) t.passed++; else t.failed++
        console.warn((ok ? "  PASS  " : "  FAIL  ") + name + (ok || got === undefined ? "" : "  [" + got + "]"))
    }
    BarHost { id: host; screen: Quickshell.screens[0] }
    readonly property var panel: { const s = host.bar && host.bar.panels ? host.bar.panels.slots.find(s => s.kind === "right") : null; return s ? s.panel : null }
    PwObjectTracker { objects: Pipewire.nodes.values }

    function all(obj, pred, out) { if (!obj) return out; for (const c of obj.children || []) { if (c.visible === false) continue; if (pred(c)) out.push(c); t.all(c, pred, out) } return out }
    function named(name) { return t.all(t.panel, o => o.objectName === name && o.enabled, [])[0] || null }
    function button(name) { return t.all(t.panel, o => o.activated !== undefined && o.enabled && o.Accessible.name === name, [])[0] || null }
    function rows() { return t.all(t.panel, o => o.focusIt !== undefined && o.sub !== undefined && o.enabled, []) }
    function cards() { return t.all(t.panel, o => o.said !== undefined && o.primary !== undefined, []).sort((a, b) => a.y - b.y) }
    function sliders() { return t.all(t.panel, o => o.moved !== undefined && o.most !== undefined && o.enabled, []) }
    function press(o, what) { if (!o) { t.check("there is something to press: " + what, false); return } o.activated() }
    function text() { return t.all(t.panel, o => o.text !== undefined && o.font !== undefined && o.enabled, []).map(o => o.text).join("|") }
    function key(code) { Quickshell.execDetached([Quickshell.env("BAR_WTYPE"), "-s", "100", "-k", code]) }
    function note(app, title, body, actions, hints) {
        Quickshell.execDetached(["gdbus", "call", "--session", "--dest", "org.freedesktop.Notifications", "--object-path", "/org/freedesktop/Notifications",
            "--method", "org.freedesktop.Notifications.Notify", app, "0", "", title, body, actions, hints || "{}", "0"])
    }
    FileView { id: heard; path: Quickshell.env("RP_HEARD"); blockLoading: true; printErrors: false }
    FileView { id: calls; path: Quickshell.env("RP_CALLS"); blockLoading: true; printErrors: false }
    function read(f) { f.reload(); f.waitForJob(); return f.text() }

    property var steps: []
    property int at: 0
    Timer { id: pause; onTriggered: {
        const step = t.at++
        if (step >= t.steps.length) { t.finish(); return }
        try { t.steps[step]() } catch (e) { t.check("step " + step + " ran", false, e); t.finish() }
    } }
    function then(ms) { pause.interval = ms; pause.restart() }
    property bool done: false
    function finish() { if (t.done) return; t.done = true; console.warn("right-panels: passed=" + t.passed + " failed=" + t.failed); Qt.exit(t.failed ? 1 : 0) }
    property var seen: []
    property var film: null
    FrameAnimation { running: t.film !== null; onTriggered: t.seen.push(t.film()) }

    readonly property bool sound: Quickshell.env("RP_SOUND") === "1"

    Component.onCompleted: {
        const s = [
            () => { SettingsService.set("barStyle", "drift"); t.then(1500) },
            // ── notifications ────────────────────────────────────────────────
            () => { Popups.notificationsOpen = true; t.then(1200) },
            () => {
                t.check("nothing there: it says so", t.text().includes("Nothing new") && t.button("Clear all notifications") === null, t.text())
                t.press(t.button("Do not disturb"), "moon"); t.then(200)
            },
            () => {
                t.check("the moon is do not disturb", ShellState.dnd && t.text().includes("Do not disturb is on"))
                ShellState.dnd = false
                t.note("Chat", "First", "one", "['default','','open','Open']"); t.then(500)
            },
            () => { t.note("Chat", "Second", "two", "['inline-reply','Answer']"); t.then(500) },
            () => { t.note("Disks", "Third", "three <b>bold</b>", "['a','Show files','b','Clean up']", "{'urgency': <byte 2>}"); t.then(900) },
            () => {
                t.check("three arrive while it is open, newest first", t.cards().map(c => c.said.title).join() === "Third,Second,First", t.cards().map(c => c.said.title).join())
                t.check("and stand under each other, evenly spaced", t.cards().every((c, i, a) => i === 0 || Math.abs(c.y - a[i - 1].y - a[i - 1].height - t.panel.gap) < 1), t.cards().map(c => c.y + "+" + c.height).join())
                t.check("app, time and buttons are there", t.text().includes("Chat, now") && t.button("Open: First") !== null && t.all(t.panel, o => o.label === "Open: First", []).length === 1 && t.button("Answer: Second") !== null, t.text())
                t.press(t.button("Open: First"), "Open"); t.then(700)
            },
            () => {
                t.check("a button tells the app", t.read(heard).includes("'open'"), t.read(heard))
                const c = t.cards().find(c => c.said.title === "Second"); c.focusIt(); t.key("r"); t.then(900)
            },
            () => {
                const f = t.named("field:Reply")
                t.check("R opens the answer, with the keys in it", f !== null && f.activeFocus)
                t.press(t.button("Send reply"), "Send")
                t.check("an empty answer is not sent", t.cards().some(c => c.said.title === "Second" && c.replying))
                t.key("Escape"); t.then(900)
            },
            () => {
                t.check("Escape closes the answer, not the panel", Popups.notificationsOpen && t.named("field:Reply") === null && t.cards().some(c => c.said.title === "Second"))
                t.press(t.button("Answer: Second"), "Answer"); t.then(600)
            },
            () => { const f = t.named("field:Reply"); f.text = "on my way"; f.accepted(); t.then(900) },
            () => {
                t.check("the answer goes to the app", t.read(heard).includes("on my way"), t.read(heard))
                t.check("and its card goes", !NotificationService.list.some(n => n.summary === "Second"))
                for (let i = 0; i < 12; i++) t.note("Mail", "Mail " + String(i).padStart(2, "0"), "A body that takes a line or two of the card, so that all of these do not fit on the screen at once.", "[]")
                t.then(1800)
            },
            () => {
                t.check("many: it scrolls inside the panel", t.panel.height <= 1080 - 23 && NotificationService.count >= 13, t.panel.height + " " + NotificationService.count)
                const c = t.cards()[0]; c.focusIt(); t.key("Delete"); t.then(900)
            },
            () => {
                t.check("Delete puts one away and moves on to the next", t.cards().some(c => c.visible && t.all(c, o => o.activeFocus, []).length > 0), t.cards().length + " cards, focus on " + t.panel.Window.window.activeFocusItem + " " + t.panel.Window.window.activeFocusItem.objectName)
                t.seen = []; const c = t.cards().find(c => NotificationService.list.includes(c.note)); t.film = () => c ? c.x : 0
                t.count = NotificationService.count
                c.pushed = 60; c._let(0); t.then(1000)
            },
            () => { t.film = null
                t.check("a small push settles back", NotificationService.count === t.count && Math.abs(t.cards()[0].pushed) < 0.5, t.cards()[0].pushed)
                t.cards().find(c => NotificationService.list.includes(c.note))._let(1400); t.then(900)
            },
            () => {
                t.check("a fast one puts it away", NotificationService.count === t.count - 1, NotificationService.count + " of " + t.count)
                t.press(t.button("Clear all notifications"), "Clear all")
                t.seen = []; t.film = () => t.cards().map(c => Math.round(c.x)).join(); t.then(1200)
            },
            () => {
                t.film = null
                t.check("Clear all clears all, the cards leaving one after another", NotificationService.count === 0 && t.text().includes("Nothing new")
                        && t.seen.some(f => { const x = f.split(",").map(Number); return Math.max(...x) - Math.min(...x) > 3 }), t.seen.slice(0, 12).join(" / "))
                // ── battery ──────────────────────────────────────────────────
                Popups.closeAll(); Popups.batteryOpen = true; t.then(1800)
            },
            () => {
                const s = t.text()
                t.check("battery: how full, how long, how much", s.includes("68%") && s.includes("3 h 40 min left, using 9 W"), s)
                t.check("battery: the devices around it", t.rows().map(r => r.label).join() === "Headphones,Keyboard K3,MX Master,Power settings" && s.includes("80%") && s.includes("12%"), t.rows().map(r => r.label).join())
                t.press(t.named("tab:power-saver"), "Saver"); t.then(1500)
            },
            () => {
                t.check("battery: the tier is set", /ActiveProfile.*power-saver|SetTier.*power-saver/.test(t.read(calls)) && PowerProfileService.current === "power-saver", PowerProfileService.current + " " + t.read(calls).slice(-400))
                const k = t.all(t.panel, o => o.toggled !== undefined && String(o.label || "").startsWith("Stop charging at"), [])[0]
                t.check("battery: the charge limit is offered", k !== undefined && k.label === "Stop charging at 80%", k ? k.label : "")
                t.was = k.checked; k.toggled(!k.checked); t.then(1500)
            },
            () => {
                const k = t.all(t.panel, o => o.toggled !== undefined && String(o.label || "").startsWith("Stop charging at"), [])[0]
                t.check("battery: and set", new RegExp("SetChargeThresholds.*" + (t.was ? "100" : "80")).test(t.read(calls)) && k.checked !== t.was, t.read(calls).slice(-300))
                t.press(t.named("row:Power settings"), "Power settings"); t.then(600)
            },
            () => {
                t.check("battery: Power settings opens that page", NexusState.page === "power" && !Popups.batteryOpen, NexusState.page)
                NexusState.close(); t.then(600)
            }
        ]
        if (t.sound) s.push(
            () => { Popups.audioPage = "output"; Popups.audioOpen = true; t.then(1800) },
            () => {
                t.check("sound: the outputs, the one in use marked", t.rows().map(r => r.label).sort().join() === "HDMI monitor,Headphones,Speakers" && t.rows().filter(r => r.on).length === 1, t.rows().map(r => r.label + r.on).join())
                t.sliders()[0].moved(0.42); t.then(700)
            },
            () => {
                t.check("sound: the slider is the volume", Math.abs(Pipewire.defaultAudioSink.audio.volume - 0.42) < 0.02 && Math.abs(t.sliders()[0].value - 0.42) < 0.02, Pipewire.defaultAudioSink.audio.volume)
                t.sliders()[0].muteToggled(); t.then(500)
            },
            () => {
                t.check("sound: its icon mutes", Pipewire.defaultAudioSink.audio.muted); Pipewire.defaultAudioSink.audio.muted = false
                t.other = t.rows().find(r => !r.on).label; t.press(t.named("row:" + t.other), "device"); t.then(1500)
            },
            () => {
                t.check("sound: a press changes the output", t.rows().find(r => r.on).label === t.other, t.rows().map(r => r.label + r.on).join())
                t.press(t.named("tab:input"), "Input"); t.then(1200)
            },
            () => {
                t.check("sound: the microphone has its own page", Popups.audioPage === "input" && t.rows().some(r => r.label === "Microphone") && t.sliders().length === 1, t.rows().map(r => r.label).join())
                Popups.audioPage = "mixer"; t.then(1500)
            },
            () => {
                t.check("sound: every app that plays has its own", t.sliders().map(x => x.label).sort().join() === "Film,Music", t.sliders().map(x => x.label).join())
                const film = t.sliders().find(x => x.label === "Film")
                t.goal = Math.abs(film.value - 0.3) < 0.1 ? 0.6 : 0.3      // PipeWire remembers the run before
                film.moved(t.goal); t.then(700)
            },
            () => {
                const by = n => Pipewire.nodes.values.find(x => x.isStream && x.properties["application.name"] === n)
                t.check("sound: and only that one changes", Math.abs(by("Film").audio.volume - t.goal) < 0.02 && by("Music").audio.volume > 0.9, by("Film").audio.volume + " " + by("Music").audio.volume)
                Popups.closeAll(); t.then(900)
            })
        s.push(() => { Popups.quickOpen = true; t.then(1200) }, () => {
            t.check("quick settings: Record has its arrow once there is a panel for it", (t.button("More about Record") !== null) === (BarState.panels.record !== undefined))
            Popups.closeAll(); t.then(200)
        })
        t.steps = s
        t.then(2500)
    }
    property int count: 0
    property real goal: 0
    property bool was: false
    property string other: ""
}
