//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io
import "src"
import "src/nexus"
import "src/modules/Left"   // the Shape picture's bar has the dock, as the shell does
import "src/components/config"
import "src/components/controls"
import "src/services/settings-index.js" as Index

// The real Settings window with nothing around it. tests/run-settings-look-test.sh
// presses real keys at it and asks here what came of them.
ShellRoot {
    id: root

    Nexus { id: win; screen: Quickshell.screens[0]; screenName: Quickshell.screens[0].name }

    function walk(it, f) { if (!it) return; if (f(it)) return; for (const c of it.children) root.walk(c, f) }
    function host() { let h = null; root.walk(win.contentItem, i => { if (!h && i.pageItem && i.goBack) h = i; return h !== null }); return h }
    function nav()  { let n = null; root.walk(win.contentItem, i => { if (!n && i.takeFocus && i.focusSearch && i.query !== undefined) n = i; return n !== null }); return n }
    function inside(it, of) { for (let p = it; p; p = p.parent) if (p === of) return true; return false }
    function built() { let n = 0; for (const p of PageRegistry.hostPages) if (root.host() && root.host().pageItem(p.id)) n++; return n }

    IpcHandler {
        target: "test"
        function state(): string {
            const h = root.host(), n = root.nav(), f = win.contentItem ? win.contentItem.Window.activeFocusItem : null
            const p = h ? h.pageItem(NexusState.page) : null
            const row = f => { for (let i = f; i; i = i.parent) if (i.flash && i.label !== undefined) return i.label; return "" }
            return JSON.stringify({
                look: SettingsLook.on, away: win.away, open: NexusState.open, visible: win.windowVisible, page: NexusState.page, built: root.built(),
                focus: f ? String(f.objectName || f.Accessible.name || "") : "", row: f ? row(f) : "",
                where: !f ? "" : n && root.inside(f, n) ? "sidebar" : p && root.inside(f, p) ? "page" : "window",
                ring: InputModality.keyboard, query: n ? n.query : "", found: n ? n.found.length : 0,
                w: win.contentItem ? win.contentItem.width : 0
            })
        }
        // The Shape section: its rows, which can be put back, and the picture's bar.
        function shape(): string {
            const p = root.host().pageItem("appearance"), rows = [], back = []
            let pic = null, on = false
            root.walk(p, i => {
                if (i.title !== undefined && i.visible && i.title === "Shape") on = true
                if (on && i.visible && i.label !== undefined && i.resettable !== undefined) { rows.push(i.label); if (i.resettable) back.push(i.label) }
                if (i.objectName === "picturePlates") pic = i
                return false
            })
            return JSON.stringify({ rows: rows, back: back, bar: pic ? pic.height : 0, plates: pic ? (pic.drawn.match(/M/g) || []).length : 0, height: SettingsService.barHeight, drop: pic ? pic.s.y : -1 })
        }
        // The keys on a row's slider, and a press on its Reset.
        function slider(label: string): void {
            root.walk(root.host().pageItem("appearance"), i => {
                if (i.label !== label || i.resettable === undefined || !i.visible) return false
                root.walk(i, c => { if (c.from !== undefined && c.moved) { c.forceActiveFocus(); return true } return false })
                return true
            })
        }
        function putBack(label: string): void {
            root.walk(root.host().pageItem("appearance"), i => {
                if (i.label !== label || i.resettable === undefined || !i.visible) return false
                i.resetClicked(); return true
            })
        }
        function set(key: string, value: string): void { SettingsService.set(key, value) }
        function sweep(): void { sweep.i = 0; sweep.miss = []; sweep.seen = 0; sweep.end = ""; sweep.start() }
        function swept(): string { return sweep.end }
    }

    IpcHandler {
        target: "nexus"
        function open(id: string): void { NexusState.openAt(id, "") }
        function close(): void { NexusState.close() }
    }

    // Every page, one after the other; every row of the search list on it.
    Timer {
        id: sweep
        property int i: 0
        property int seen: 0
        property var miss: []
        property string end: ""
        property bool there: false
        interval: 700; repeat: true
        onTriggered: {
            const list = PageRegistry.pages
            if (i >= list.length) { end = JSON.stringify({ pages: list.length, rows: seen, missing: miss }); stop(); return }
            const id = list[i].id
            if (!there) { NexusState.page = id; there = true; return }
            const p = root.host() ? root.host().pageItem(id) : null
            if (!p) miss.push(id + ": was not built")
            else for (const r of Index.ROWS) if (r.page === id && r.name !== list[i].title) {
                seen++
                if (!p.jumpTo(r.jump) && !r.sometimes) miss.push(id + ": " + r.jump)
            }
            miss = miss.slice(); there = false; i++
        }
    }
}
