//@ pragma UseQApplication
import QtQuick
import Quickshell
import "./src"
import "./src/windows"
import "./src/bar/state"
import "./src/services"

// The new top bars' desktop menu, shortcuts, window switcher and, on labwc, the
// workspace view. Staged in the shell's root by tests/run-cards-panel-test.sh.
ShellRoot {
    id: t
    property int passed: 0
    property int failed: 0
    function check(name, ok, got) {
        if (ok) t.passed++; else t.failed++
        console.warn((ok ? "  PASS  " : "  FAIL  ") + name + (ok || got === undefined ? "" : "  [" + got + "]"))
    }
    BarHost { id: host; screen: Quickshell.screens[0] }
    // Three apps to go between.
    Variants {
        id: apps
        model: ["One", "Two", "Three"]
        delegate: FloatingWindow {
            required property string modelData
            title: modelData; visible: true; implicitWidth: 300; implicitHeight: 200
            property string typed: ""
            Rectangle { anchors.fill: parent; color: "#223"; focus: true; Keys.onPressed: e => { typed += e.text } }
        }
    }
    readonly property var win: host.bar ? host.bar.panels : null
    function slot(kind) { return t.win.slots.find(s => s.kind === kind) }
    readonly property var card: t.win ? t.slot("card").panel : null
    function all(obj, pred, out) {
        if (!obj) return out
        if (pred(obj)) out.push(obj)
        for (const c of obj.children || []) t.all(c, pred, out)
        return out
    }
    function named(obj, name) { return t.all(obj, o => o.objectName === name, [])[0] || null }
    function texts(obj) { return t.all(obj, o => o.text !== undefined && o.visible && typeof o.text === "string" && o.text !== "", []).map(o => o.text) }
    function pointer(steps) { Quickshell.execDetached([Quickshell.env("BAR_PYTHON"), Quickshell.env("BAR_POINTER"), "1920", "1080"].concat(steps.map(String))) }
    function key(args) { Quickshell.execDetached([Quickshell.env("BAR_WTYPE")].concat(["-s", "300"], args)) }
    // On labwc the sheet lists what rc.xml binds: all of it, here.
    function bindAll() {
        const L = { SUPER: "W", CTRL: "C", ALT: "A", SHIFT: "S" }, out = []
        for (const g of KeybindService.groupedActions) for (const a of g.actions) {
            const c = KeybindService.shortcutText(a).split("+").map(p => p.trim()).filter(p => p !== "")
            if (c.length) out.push('<keybind key="' + c.map((p, i) => i < c.length - 1 ? L[p] || p : p).join("-") + '"><action name="Execute" command="true"/></keybind>')
        }
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$HOME/.config/labwc"; printf "%s" "$1" > "$HOME/.config/labwc/rc.xml"', "sh", "RIME-KEYBINDS-BEGIN " + out.join(" ") + " KEYBINDS-END"])
    }
    function typed() { return apps.instances.map(w => w.typed).join("") }

    property var steps: []
    property int now: 0
    property var keep: null
    Timer { id: pause; onTriggered: {
        const step = t.now++
        try { t.steps[step]() } catch (e) { t.check("step " + step + " ran", false, e); t.finish() }
    } }
    function then(ms) { pause.interval = ms; pause.restart() }
    function finish() {
        console.warn("cards-panel: passed=" + t.passed + " failed=" + t.failed)
        Qt.exit(t.failed ? 1 : 0)
    }

    Component.onCompleted: {
        t.steps = [
            () => { t.bindAll(); SettingsService.set("barStyle", "floe"); t.then(1500) },

            // ── The desktop's menu ───────────────────────────────────────────
            () => { t.pointer(["move", 700, 300]); t.then(500) },
            () => { Popups.contextMenuOpen = true; t.then(1300) },
            () => {
                const s = t.slot("point"), p = s.panel, f = s.body.frame
                t.check("the menu opens where the pointer is", p !== null && Math.abs(f.l - 700) < 14 && Math.abs(f.y - 300) < 14, JSON.stringify(f))
                t.check("all it offered before is in it", t.texts(p).join() === DesktopMenuService.entries.filter(e => !e.separator).map(e => e.label).join() && p.targets().length === 8, t.texts(p).join())
                t.check("nothing is lit before somebody chooses", !p.targets().some(c => c.activeFocus))
                t.key(["-k", "Down", "-k", "Down"]); t.then(1000)
            },
            () => {
                const p = t.slot("point").panel
                t.check("the arrows go down it", p.targets()[1].activeFocus)
                t.key(["-k", "Up", "-k", "Up"]); t.then(1000)
            },
            () => {
                const p = t.slot("point").panel, all = p.targets()
                t.check("…and round the end", all[all.length - 1].activeFocus)
                t.key(["-k", "Return"]); t.then(1400)
            },
            () => {
                t.check("logging out asks first", Popups.confirmOpen && Popups.confirmAction === "logout" && !Popups.contextMenuOpen)
                Popups.cancelConfirm(); t.pointer(["move", 1900, 1060]); t.then(700)
            },
            () => { Popups.contextMenuOpen = true; t.then(1300) },
            () => {
                const f = t.slot("point").body.frame
                t.check("in the corner it stays inside the screen", f.r <= 1920 - 11 && f.r > 1880 && f.y + f.h <= 1080 - 11 && f.y + f.h > 1040, JSON.stringify(f))
                t.pointer(["click", 300, 500]); t.then(1200)
            },
            () => { t.check("a click beside it closes it", !Popups.contextMenuOpen && !t.win.alive); Popups.contextMenuOpen = true; t.then(1300) },
            () => {
                const f = t.slot("point").body.frame
                t.check("opened again it is where the pointer now rests", Math.abs(f.l - 300) < 14 && Math.abs(f.y - 500) < 14, JSON.stringify(f))
                Popups.contextMenuOpen = false; t.then(1000)
            },

            // ── The shortcuts ────────────────────────────────────────────────
            () => { Popups.cheatSheetOpen = true; t.then(1500) },
            () => {
                const p = t.card
                t.check("the shortcuts are up, with their filter ready", p !== null && p.key === "shortcuts" && t.named(p, "shortcutsFilter").input.activeFocus, p)
                t.keep = t.texts(p).length
                t.check("it lists shortcuts", t.keep > 20, t.keep)
                t.key(["window"]); t.then(1200)
            },
            () => {
                const p = t.card, n = t.texts(p).length
                t.check("typing filters them", t.named(p, "shortcutsFilter").text === "window" && n > 2 && n < t.keep, n + " of " + t.keep)
                t.key(["-k", "Escape"]); t.then(1200)
            },
            () => {
                t.check("Escape clears the filter first", Popups.cheatSheetOpen && t.named(t.card, "shortcutsFilter").text === "" && t.texts(t.card).length === t.keep)
                t.key(["zzqq"]); t.then(1200)
            },
            () => {
                t.check("it says when nothing matches", t.texts(t.card).some(s => s.startsWith("No shortcut matches")))
                t.key(["-k", "Escape", "-s", "200", "-k", "Escape"]); t.then(2000)
            },
            () => { t.check("…then closes", !Popups.cheatSheetOpen && !t.win.alive); t.then(50) },

            // ── The window switcher ──────────────────────────────────────────
            () => { WindowSwitcherService.next(); t.then(1100) },
            () => {
                const p = t.card
                t.check("one press shows the switcher on the window before this one", p !== null && p.key === "switcher" && p.index === 1 && p.list.length === 3, p && p.key + p.index)
                t.check("its title is written out", t.named(p, "switcherTitle").text === WindowSwitcherService.labelFor(WindowSwitcherService.selected))
                t.check("the marker is on it", Math.abs(t.named(p, "switcherMark").x - (p.tileW + p.space)) < 1.5, t.named(p, "switcherMark").x)
                t.check("it does not have the keyboard", !p.activeFocus)
                t.key(["ab"]); t.then(1000)
            },
            () => {
                t.check("a key meant for an app gets there", t.typed().endsWith("ab"), t.typed())
                WindowSwitcherService.next(); WindowSwitcherService.next(); t.then(600)
            },
            () => {
                t.check("held on, it goes round", t.card.index === 0)
                WindowSwitcherService.prev(); t.then(600)
            },
            () => {
                t.check("the other way too", t.card.index === 2 && Math.abs(t.named(t.card, "switcherMark").x - 2 * (t.card.tileW + t.card.space)) < 1.5)
                WindowSwitcherService.commit(); t.then(60)
            },
            () => { t.check("on its way out it still shows its windows", t.card !== null && t.card.list.length === 3); t.then(1200) },
            () => {
                t.check("gone, nothing is on screen", !t.win.alive && t.card === null)
                WindowSwitcherService.next(); WindowSwitcherService.commit(); t.then(1200)
            },
            () => {
                t.check("a tap too quick to see leaves nothing behind", !t.win.alive && !WindowSwitcherService.open)
                Popups.quickOpen = true; t.then(1000)
            },
            () => { WindowSwitcherService.next(); t.then(1200) },
            () => {
                t.check("over an open panel it takes its place", t.card !== null && t.card.key === "switcher" && t.slot("right").panel === null)
                WindowSwitcherService.cancel(); Popups.closeAll(); t.then(1200)
            },

            // ── The workspaces, where the compositor does not tell where windows are ──
            () => { Popups.overviewOpen = true; t.then(1500) },
            () => {
                const p = t.card, g = t.named(p, "overviewGrid"), said = t.named(p, "overviewUntold")
                t.check("labwc: its workspaces are there to go to", g.count === CompositorService.workspaces.length && g.count > 0, g.count)
                t.check("…no window is drawn on one, for nobody knows where it is", g.windows.length === 0 && !g.canMove)
                t.check("…and it says so", said !== null && said.visible && /does not tell where a window is/.test(said.text))
                const rows = p.targets().filter(c => c.Accessible.name.startsWith("Go to "))
                t.check("the open windows are listed, to go to or close", rows.length === 3 && p.targets().filter(c => c.Accessible.name.startsWith("Close ")).length === 3, rows.length)
                Popups.closeAll(); t.then(1000)
            },
            () => {
                t.check("closed, no picture is taken and nothing is on screen", !t.win.alive)
                t.finish()
            }
        ]
        t.then(3000)
    }
}
