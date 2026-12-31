//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io
import "./src"
import "./src/windows"
import "./src/bar/state"
import "./src/services"

// The network panel of the new top bar on a pretend NetworkManager and BlueZ
// (tests/lib/fake-radios.py). Staged in the shell's root and run by
// tests/run-network-panel-test.sh.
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

    readonly property string dir: Quickshell.env("FAKE_RADIOS")
    FileView { id: state; path: t.dir + "/state.json"; blockLoading: true; blockWrites: true; printErrors: false }
    FileView { id: log; path: t.dir + "/log"; blockLoading: true; printErrors: false }
    function now() { state.reload(); state.waitForJob(); return JSON.parse(state.text()) }
    function put(change) { state.setText(JSON.stringify(Object.assign(t.now(), change))) }
    function said() { log.reload(); log.waitForJob(); return log.text() }

    function all(obj, pred, out) {
        if (!obj) return out
        for (const c of obj.children || []) { if (c.visible === false) continue; if (pred(c)) out.push(c); t.all(c, pred, out) }
        return out
    }
    function named(name) { return t.all(t.panel, o => o.objectName === name && o.enabled, [])[0] || null }
    function button(name) { return t.all(t.panel, o => o.activated !== undefined && o.enabled && o.Accessible.name === name, [])[0] || null }
    function sw(name) { return t.all(t.panel, o => o.toggled !== undefined && o.activated !== undefined && o.enabled && o.Accessible.name === name, [])[0] || null }
    function rows() { return t.all(t.panel, o => o.focusIt !== undefined && o.sub !== undefined && o.enabled, []) }
    function row(name) { return t.rows().find(r => r.label === name) || null }
    function press(o, what) { if (!o) { t.check("there is something to press: " + what, false); return } o.activated() }
    function type(label, text) { const f = t.named("field:" + label); if (!f) { t.check("there is a field " + label, false); return } f.text = text; f.textEdited() }
    function open(page) { Popups.closeAll(); Popups.networkPage = page; Popups.networkOpen = true }
    function text() { return t.all(t.panel, o => o.text !== undefined && o.font !== undefined && o.enabled, []).map(o => o.text).join("|") }

    property var frames: []
    property bool film: false
    FrameAnimation {
        running: t.film && t.panel !== null
        onTriggered: {
            const m = t.named("tabMarker"), tab = t.named("tab:wifi")
            if (m && tab) t.frames.push({ x: m.x, w: m.width, y: tab.mapToItem(null, 0, 0).y, tx: tab.mapToItem(null, 0, 0).x })
        }
    }

    property var steps: []
    property int at: 0
    Timer { id: pause; onTriggered: {
        const step = t.at++
        if (step >= t.steps.length) { t.finish(); return }
        try { t.steps[step]() } catch (e) { t.check("step " + step + " ran", false, e); t.finish() }
    } }
    function then(ms) { pause.interval = ms; pause.restart() }
    property bool done: false
    function finish() {
        if (t.done) return
        t.done = true
        console.warn("network-panel: passed=" + t.passed + " failed=" + t.failed)
        Qt.exit(t.failed ? 1 : 0)
    }
    property int quiet: 0

    Component.onCompleted: {
        t.steps = [
            () => { SettingsService.set("barStyle", "floe"); t.then(1200) },
            () => { t.open("wifi"); t.then(2500) },
            // ── Wi-Fi ────────────────────────────────────────────────────────
            () => {
                t.check("Wi-Fi: the one in use stands first, then the strongest", t.rows().map(r => r.label).join() === "Home,Cafe: Corner,Uni,Guest,Other network", t.rows().map(r => r.label).join())
                t.check("each says what it is", t.row("Home").sub === "Connected" && t.row("Cafe: Corner").sub === "Secured" && t.row("Guest").sub === "Open", t.rows().map(r => r.sub).join())
                t.press(t.named("row:Cafe: Corner"), "Cafe"); t.then(1500)
            },
            () => {
                t.check("a secured network asks for its password, and the field has the keys", t.row("Cafe: Corner").open && t.named("field:Password") && t.named("field:Password").activeFocus, t.row("Cafe: Corner").sub)
                t.check("what is typed is not shown", t.named("field:Password").displayText !== undefined && t.named("field:Password").echoMode === TextInput.Password)
                t.type("Password", "wrong-secret-1"); t.press(t.button("Connect"), "Connect"); t.then(1500)
            },
            () => {
                t.check("a wrong one says so and can be typed again", t.row("Cafe: Corner").open && t.row("Cafe: Corner").warns && t.named("field:Password").text === "", t.row("Cafe: Corner").sub)
                t.check("the half-made profile an older Shell left is gone, and none came for it", !t.now().saved.includes("Cafe: Corner"), JSON.stringify(t.now().saved))
                t.type("Password", "right secret $1"); t.named("field:Password").accepted(); t.then(1500)
            },
            () => {
                t.check("the right one connects", t.now().active === "Cafe: Corner" && t.row("Cafe: Corner").on && !t.row("Cafe: Corner").open && t.rows()[0].label === "Cafe: Corner", t.now().active)
                t.press(t.named("row:Uni"), "Uni"); t.then(1500)
            },
            () => {
                t.check("a network with user names asks for both", t.named("field:User name") !== null && t.named("field:User name").activeFocus)
                t.check("the try without a password left no profile behind", !t.now().saved.includes("Uni"), JSON.stringify(t.now().saved))
                t.type("User name", "ada"); t.type("Password", "uni:pass word"); t.press(t.button("Connect"), "Connect"); t.then(1500)
            },
            () => {
                t.check("and connects with them", t.now().active === "Uni", t.now().active + " " + t.row("Uni").sub)
                t.press(t.named("row:Other network"), "Other"); t.then(300)
            },
            () => {
                t.type("Network name", "Attic"); t.type("Password", "short")
                t.check("a password that is too short cannot be sent", !t.button("Connect").interactive)
                t.type("Password", "attic-secret"); t.press(t.button("Connect"), "Connect"); t.then(1500)
            },
            () => {
                t.check("a hidden network joins by name", t.now().active === "Attic" && t.row("Attic") !== null && t.row("Attic").on, t.now().active)
                const l = t.said()
                t.check("no password on any command line", !/wrong-secret-1|right secret|uni:pass word|attic-secret/.test(l))
                t.press(t.button("Forget Attic"), "Forget"); t.then(400)
            },
            () => {
                t.check("forgetting asks first, with the keys on Cancel", t.row("Attic").open && t.button("Keep Attic") && t.button("Keep Attic").activeFocus && t.now().saved.includes("Attic"))
                t.press(t.button("Keep Attic"), "Cancel"); t.then(300)
            },
            () => {
                t.check("Cancel keeps it", !t.row("Attic").open && t.now().saved.includes("Attic"))
                t.press(t.button("Forget Attic"), "Forget"); t.then(300)
            },
            () => { const b = t.all(t.panel, o => o.tone === "bad" && o.enabled, [])[0]; t.press(b, "Forget"); t.then(1500) },
            () => {
                t.check("Forget forgets it", !t.now().saved.includes("Attic") && t.now().active === "", JSON.stringify(t.now().saved))
                t.press(t.named("row:Home"), "Home"); t.then(1200)
            },
            () => {
                t.check("a saved one joins without a question", t.now().active === "Home")
                t.press(t.button("Disconnect from Home"), "Disconnect"); t.then(1200)
            },
            () => {
                t.check("Disconnect leaves it", t.now().active === "")
                const many = []; for (let i = 0; i < 40; i++) many.push({ ssid: "Network with quite a long name that goes on, number " + i, signal: 90 - i, pw: "x" })
                t.put({ wifi: many }); t.press(t.button("Look for networks again"), "rescan"); t.then(1500)
            },
            () => {
                const list = t.all(t.panel, o => o.lines !== undefined && o.enabled, [])[0]
                t.check("forty networks scroll inside the panel", t.rows().length === 41 && list.interactive && t.panel.height < 700, t.rows().length + " " + t.panel.height)
                t.rows()[39].focusIt()
                t.then(200)
            },
            () => {
                const list = t.all(t.panel, o => o.lines !== undefined && o.enabled, [])[0]
                t.check("and follow the keyboard", list.contentY > 1000, list.contentY)
                t.put({ wifi: [] }); t.press(t.button("Look for networks again"), "rescan"); t.then(1200)
            },
            () => {
                t.check("none: it says so", t.text().includes("No networks found"), t.text())
                t.press(t.sw("Wi-Fi"), "switch"); t.then(1200)
            },
            () => {
                t.check("off: it says so, and offers nothing else", !t.now().radio && t.text().includes("Wi-Fi is off") && t.rows().length === 0, t.text())
                t.press(t.sw("Wi-Fi"), "switch"); t.then(1200)
            },
            // ── the tabs ─────────────────────────────────────────────────────
            () => {
                t.check("on again", t.now().radio)
                t.frames = []; t.film = true
                t.named("tab:wifi").forceActiveFocus(Qt.TabFocusReason)
                t.press(t.named("tab:hotspot"), "Hotspot tab"); t.then(1300)
            },
            () => {
                t.film = false
                const f = t.frames, a = f[0], z = f[f.length - 1], wide = Math.max(...f.map(c => c.w))
                t.check("from tab to tab the row stays still", f.length > 5 && f.every(c => Math.abs(c.y - a.y) < 0.6 && Math.abs(c.tx - a.tx) < 0.6), f.length)
                t.check("only its marker moves, and stretches on the way", z.x > a.x + 200 && wide > z.w * 1.2, a.x + " " + z.x + " " + wide + " " + z.w)
                t.check("the same panel, the next page", t.panel.key === "hotspot" && Popups.networkPage === "hotspot" && t.named("field:Hotspot name") !== null && t.rows().length === 0)
                t.check("the keyboard stays in the panel", t.panel.activeFocus)
                // ── hotspot ──────────────────────────────────────────────────
                t.type("Hotspot password", "seven77")
                t.check("hotspot: a short password cannot be saved", !t.button("Save hotspot settings").interactive && t.text().includes("at least 8"))
                t.type("Hotspot password", "hot-secret-88"); t.type("Hotspot name", "Barn"); t.press(t.button("Save hotspot settings"), "Save"); t.then(900)
            },
            () => {
                t.check("hotspot: saved, and not through a command line", conf.text().includes("hot-secret-88") && conf.text().includes("Barn") && !t.said().includes("hot-secret-88") && t.button("Save hotspot settings") === null, conf.text())
                t.press(t.sw("Hotspot"), "switch"); t.then(1500)
            },
            () => {
                t.check("hotspot: without a cable it says why not", t.text().includes("Connect a network cable first"), t.text())
                t.put({ wifi: [{ ssid: "Home", signal: 80, pw: "h" }] })
                t.press(t.named("tab:bluetooth"), "Bluetooth tab"); t.then(1800)
            },
            // ── Bluetooth ────────────────────────────────────────────────────
            () => {
                t.check("Bluetooth: connected first, then known, then new", t.rows().map(r => r.label).join() === "Mouse,Buds,Speaker,Old keyboard,Pair a new device", t.rows().map(r => r.label).join())
                t.press(t.named("row:Buds"), "Buds"); t.then(1500)
            },
            () => {
                t.check("a press connects a known one", t.now().bt[1].on && t.row("Buds").on)
                t.press(t.button("Disconnect Mouse"), "Disconnect"); t.then(1500)
            },
            () => {
                t.check("Disconnect ends it", !t.now().bt[0].on)
                t.press(t.button("Pair Old keyboard with a PIN"), "PIN"); t.then(400)
            },
            () => {
                t.check("a PIN has its field, with the keys", t.named("field:PIN") !== null && t.named("field:PIN").activeFocus)
                t.type("PIN", "482913"); t.named("field:PIN").accepted(); t.then(6500)
            },
            () => {
                t.check("it pairs with the PIN, on no command line", t.now().bt[3].paired && !t.said().includes("482913"))
                t.press(t.button("Remove Old keyboard"), "Remove"); t.then(300)
            },
            () => { t.press(t.all(t.panel, o => o.tone === "bad" && o.enabled, [])[0], "Remove"); t.then(1500) },
            () => {
                t.check("Remove asks, then removes", !t.now().bt[3].paired)
                t.press(t.sw("Bluetooth"), "switch"); t.then(1200)
            },
            () => {
                t.check("Bluetooth off: it says so", !t.now().power && t.text().includes("Bluetooth is off") && t.rows().length === 0, t.text())
                t.press(t.named("tab:vpn"), "VPN tab"); t.then(1800)
            },
            // ── VPN ──────────────────────────────────────────────────────────
            () => {
                t.check("VPN: every connection has a switch", t.rows().map(r => r.label).join() === "Home VPN,Work \"$(touch " + t.dir + "/oops)\",sing-box", t.rows().map(r => r.label).join())
                t.press(t.button("Work \"$(touch " + t.dir + "/oops)\""), "Work"); t.then(1500)
            },
            () => {
                t.check("one comes up, the other goes down, by name", t.now().vpn[1].on && !t.now().vpn[0].on, JSON.stringify(t.now().vpn))
                t.press(t.button("Kill switch"), "Kill switch"); t.then(1500)
            },
            () => {
                t.check("the kill switch ends them all", t.now().vpn.every(v => !v.on), JSON.stringify(t.now().vpn))
                t.check("and says it does not block the network", t.text().includes("does not block"))
                t.put({ present: false, adapter: false })
                ShellState.vpnRefreshTimer.stop()
                Popups.closeAll(); t.then(1500)
            },
            () => { t.quiet = t.said().length; t.then(9000) },
            () => {
                t.check("closed, it asks nobody anything", t.said().length === t.quiet, t.said().slice(t.quiet))
                t.open("wifi"); t.then(2000)
            },
            () => {
                t.check("no Wi-Fi in the machine: it says so", t.text().includes("No Wi-Fi adapter") && t.rows().length === 0, t.text())
                t.press(t.named("tab:bluetooth"), "Bluetooth tab"); t.then(1500)
            },
            () => {
                t.check("no Bluetooth in the machine: it says so", t.text().includes("No Bluetooth adapter"), t.text())
                SettingsService.set("reduceMotion", true); t.then(300)
            },
            () => { t.press(t.named("tab:wifi"), "Wi-Fi tab"); t.then(60) },
            () => {
                const m = t.named("tabMarker")
                t.check("with reduced motion the marker is just there", Math.abs(m.x - t.named("tab:wifi").x) < 0.6, m.x)
                Popups.closeAll(); t.then(300)
            }
        ]
        t.then(2000)
    }
    FileView { id: conf; path: Quickshell.env("HOME") + "/.config/rime-shell/src/user_data/hotspot.json"; watchChanges: true; onFileChanged: reload(); printErrors: false }
}
