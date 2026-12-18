import QtQuick
import Quickshell
import "../src"
import "../src/popups"
import "../src/nexus"
import "../src/windows"
import "../src/services/search.js" as Search

// ─────────────────────────────────────────────────────────────────────────────
// declutter-test.qml — Declutter shell, on the real Dashboard and the real
// settings host, at the output size tests/run-declutter-test.sh gives it.
// DECLUTTER_START says how settings.json started: "on" (the setting read at
// start) or "off" (switched on live, then off again, then on).
//
//   Home       eight tiles, in order, none cut and no scrolling; a More row
//              that opens a second grid in place with the rest in it
//   clock      the clock alone and a Timer & alarms button, which brings the
//              tabs back
//   tabs       Home, System, Apps, More, Settings; More is the selected slot
//              on Agents, its menu lists Agents, Tasks and Phone and opens one
//   height     the panel is one height on Home, System, Agents and Tasks
//   System     the power profile is a row that goes to Settings → Power
//   sidebar    twelve rows and a folded Advanced, without scrolling; a deep
//              link to an Advanced page unfolds it; Pair a device lights
//              Devices; the search finds "dnd" and opens Layout at it
//   keyboard   every control the setting adds is a Tab stop with a name
//   live       off puts every tile, tab and page back in its own order;
//              on again moves them out again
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
    readonly property string start: Quickshell.env("DECLUTTER_START") || "on"
    function tag(s) { return root.mode + " " + s }

    QtObject { id: fakeBar; property var screen: root.scr; property int cWidth: 300 }
    Dashboard { id: dash; anchorWindow: fakeBar }
    // The shortcut sheet, built as shell.qml builds it.
    LazyLoader {
        id: sheetLoader
        active: Popups.cheatSheetOpen || Popups.cheatSheetMapped
        CheatSheet {}
    }

    // The settings host at the size Nexus gives it on this output.
    FloatingWindow {
        id: win
        readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(root.scr.width, root.scr.height) }
        implicitWidth:  Math.min(root.scr.width - theme.px(80), theme.px(920))
        implicitHeight: Math.min(root.scr.height - theme.px(80), theme.px(620))
        visible: true
        color: "#101012"
        SettingsHost {
            id: host
            anchors.fill: parent
            theme: win.theme
            page: NexusState.page
            onPageSelected: function (id) { NexusState.page = id }
        }
    }

    // ── finding things ───────────────────────────────────────────────────────
    function walk(it, f) {
        if (!it) return
        f(it)
        const kids = it.children || []
        for (let i = 0; i < kids.length; i++) root.walk(kids[i], f)
    }
    function find(it, pred) { let hit = null; root.walk(it, x => { if (!hit && pred(x)) hit = x }); return hit }
    function all(it, pred) { const out = []; root.walk(it, x => { if (pred(x)) out.push(x) }); return out }
    function shown(it) {
        for (let p = it; p; p = p.parent) if (!p.visible || p.opacity === 0) return false
        return true
    }
    function homePage()  { return root.find(dash.contentItem, x => x.colW !== undefined && x.clockH !== undefined) }
    function quick()     { return root.find(dash.contentItem, x => x.declutter !== undefined && x.moreOpen !== undefined) }
    function grid()      { return root.find(dash.contentItem, x => x.objectName === "quickTileGrid") }
    function tilesIn(g)  {
        return g ? Array.from(g.children).filter(c => c.label !== undefined && c.visible && c.width > 0) : []
    }
    function labels(g)   { return root.tilesIn(g).map(t => t.label) }
    function tabBar()    { return root.find(dash.contentItem, x => x.hSlotWidth !== undefined && x.model
                                                             && x.model.length > 0 && x.model[0].key === "home") }
    function clockTabs() { return root.find(dash.contentItem, x => x.stackFallback === true) }
    function nav()       { return root.find(host, x => x.advancedIds !== undefined) }
    function navFlick(n) { return root.find(n, x => x.contentY !== undefined && x.flickableDirection !== undefined) }

    readonly property var eight: ["Wi-Fi", "Bluetooth", "Airplane Mode", "Night Light",
                                  "Caffeine", "Focus Mode", "Do Not Disturb", "Screen Recording"]
    property var baseline: []        // the tiles' order with the setting off
    // The Dashboard body's height on each page visited, by page key.
    property var heights: ({})
    function noteHeight() {
        const b = root.find(dash.contentItem, x => x.family === "centerBloom")
        const h = root.heights; h[Popups.dashboardPage] = b ? Math.round(b.result.bounds.h) : -1
        root.heights = h
    }
    property var baselineTabs: []

    // A control the setting adds: reachable with Tab, and given a role and a
    // name for a reader.
    function reachable(stage, objName, item) {
        const it = item || root.find(dash.contentItem, x => x.objectName === objName)
                   || root.find(host, x => x.objectName === objName)
        root.check(root.tag(stage + ": " + objName + " is a named Tab stop with a role"),
                   it && it.activeFocusOnTab === true && String(it.Accessible.name) !== ""
                      && it.Accessible.role !== Accessible.NoRole,
                   it ? "tab " + it.activeFocusOnTab + ", role " + it.Accessible.role
                        + ", name '" + it.Accessible.name + "'" : "not found")
    }
    // The tile's own handlers: the chevron, and the right-click and long-press
    // TapHandlers beside it (pointer handlers live in data, not children).
    function tileChevron(label) {
        return root.find(dash.contentItem, x => x.objectName === "tileChevron"
                                                && x.Accessible.name === label + " settings")
    }
    function tileHandler(label, button) {
        const c = root.tileChevron(label)
        const d = c ? Array.from(c.parent.data) : []
        return d.find(h => h.acceptedButtons === button && h.longPressed !== undefined) || null
    }
    function backHome() {
        Popups.closeAll()
        NexusState.close()
        Popups.dashboardScreen = root.scr.name
        Popups.dashboardPage = "home"
        Popups.dashboardOpen = true
    }

    function checkOn(stage) {
        const g = root.grid(), q = root.quick()
        root.check(root.tag(stage + ": the setting is on"), SettingsService.declutterShell === true)
        root.check(root.tag(stage + ": Home shows eight tiles, in order"),
                   JSON.stringify(root.labels(g)) === JSON.stringify(root.eight), JSON.stringify(root.labels(g)))
        const flick = g ? g.parent.parent : null
        const more = root.find(dash.contentItem, x => x.objectName === "quickMoreRow")
        root.check(root.tag(stage + ": the More row is there"), more !== null && root.shown(more))
        if (flick && more) {
            const r = more.mapToItem(flick, 0, 0)
            root.check(root.tag(stage + ": nothing on Home scrolls"),
                       flick.contentHeight <= flick.height + 1 && r.y + more.height <= flick.height + 1,
                       "content " + Math.round(flick.contentHeight) + " in " + Math.round(flick.height)
                       + ", More at " + Math.round(r.y) + "+" + Math.round(more.height))
        }
        const ct = root.clockTabs()
        const tb = root.find(dash.contentItem, x => x.objectName === "clockTimersButton")
        root.check(root.tag(stage + ": the clock card shows the clock and Timer & alarms"),
                   ct && !ct.visible && tb && root.shown(tb))
        const bar = root.tabBar()
        root.check(root.tag(stage + ": the tab bar is Home, System, Apps, More, Settings"),
                   bar && JSON.stringify(bar.model.map(t => t.key))
                          === JSON.stringify(["home", "stats", "launcher", "more", "settings"]),
                   bar ? JSON.stringify(bar.model.map(t => t.key)) : "no bar")
        const n = root.nav(), f = root.navFlick(n)
        const rows = n ? n.list.map(e => e.title) : []
        root.check(root.tag(stage + ": the settings list is twelve pages and Advanced"),
                   rows.length === 13 && rows[12] === "Advanced" && rows.indexOf("Devices") >= 0, JSON.stringify(rows))
        root.check(root.tag(stage + ": the settings list fits without scrolling"),
                   f && f.contentHeight <= f.height + 1,
                   f ? Math.round(f.contentHeight) + " in " + Math.round(f.height) : "no list")
        for (const o of ["quickMoreRow", "tileChevron", "clockTimersButton", "navSearch"])
            root.reachable(stage, o)
        const adv = n ? root.find(n, x => x.header === true && x.modelData !== undefined) : null
        root.reachable(stage, "Advanced header", adv)
    }

    property var steps: [
        function () {
            root.baselineTabs = DashboardLayout.tabs.concat([DashboardLayout.settingsTab]).map(t => t.key)
            if (root.start === "off") {
                root.check(root.tag("off at start: the setting is off"), SettingsService.declutterShell === false)
                root.baseline = root.labels(root.grid())
                root.check(root.tag("off: Home has every tile in one grid"), root.baseline.length >= 11,
                           JSON.stringify(root.baseline))
                const n = root.nav()
                root.check(root.tag("off: the settings list is every page"),
                           n && n.list.length === PageRegistry.pages.length)
                SettingsService.set("declutterShell", true)
            } else {
                root.baseline = ["Wi-Fi", "Bluetooth", "Airplane Mode", "Hotspot", "Night Light", "Caffeine",
                                 "Focus Mode", "Do Not Disturb", "Screen Recording"]
            }
        },
        function () {
            root.checkOn(root.start === "off" ? "switched on" : "on at start"); root.noteHeight()
            const c = root.tileChevron("Wi-Fi")
            if (c) c.activated()
        },
        function () {
            root.check(root.tag("a tile's chevron opens its settings (Wi-Fi → the Wi-Fi pane)"),
                       Popups.networkOpen && Popups.networkPage === "wifi",
                       "network " + Popups.networkOpen + " on " + Popups.networkPage)
            root.backHome()
        },
        function () {
            const h = root.tileHandler("Night Light", Qt.LeftButton)
            root.check(root.tag("a tile has a long-press handler"), h !== null)
            if (h) h.longPressed()
        },
        function () {
            root.check(root.tag("a long press opens the tile's settings (Night Light → Appearance)"),
                       NexusState.open && NexusState.page === "appearance", NexusState.page)
            root.backHome()
        },
        function () {
            const h = root.tileHandler("Do Not Disturb", Qt.RightButton)
            root.check(root.tag("a tile has a right-click handler"), h !== null)
            if (h) h.tapped(null, Qt.RightButton)
        },
        function () {
            root.check(root.tag("a right-click opens the tile's settings (Do Not Disturb → Layout & Behavior)"),
                       NexusState.open && NexusState.page === "layout", NexusState.page)
            root.backHome()
        },
        function () {},
        function () {
            const more = root.find(dash.contentItem, x => x.objectName === "quickMoreRow")
            if (more) more.activated()
        },
        function () {
            const mg = root.find(dash.contentItem, x => x.objectName === "quickMoreGrid")
            const extra = root.labels(mg)
            root.check(root.tag("More opens the rest of the tiles in place"),
                       mg && root.shown(mg) && extra.indexOf("Hotspot") >= 0 && extra.indexOf("Notepad") >= 0,
                       JSON.stringify(extra))
            const q = root.quick(); if (q) q.moreOpen = false
            const tb = root.find(dash.contentItem, x => x.objectName === "clockTimersButton")
            if (tb) tb.activated()
        },
        function () {
            const ct = root.clockTabs()
            root.check(root.tag("Timer & alarms brings the clock's tabs back"), ct && ct.visible && ct.currentPage === "timer")
            if (ct) ct.pageChanged("clock")
            Popups.dashboardPage = "agents"
        },
        function () {
            root.noteHeight()
            const bar = root.tabBar()
            root.check(root.tag("on Agents, More is the selected slot"), bar && bar.currentIndex === 3,
                       bar ? "index " + bar.currentIndex : "no bar")
            if (bar) bar.actionTriggered("more")
        },
        function () {
            const m = root.find(dash.contentItem, x => x.objectName === "dashMoreMenu")
            const rows = m ? root.all(m, x => x.modelData !== undefined && x.modelData.key !== undefined
                                              && x.activated !== undefined) : []
            root.check(root.tag("More opens a menu of Agents, Tasks, Phone, and Volume & brightness"),
                       m && m.visible && JSON.stringify(rows.map(r => r.modelData.label))
                           === JSON.stringify(["Agents", "Tasks", "Phone", "Volume & brightness"]),
                       JSON.stringify(rows.map(r => r.modelData.label)))
            // A row names its shortcut only when it has one: Tasks and the
            // panel are bound by default, Agents and Phone are not.
            const named = rows.map(r => String(r.Accessible.name))
            root.check(root.tag("the menu shows a shortcut only where one is bound"),
                       JSON.stringify(named) === JSON.stringify(["Agents", "Tasks, SUPER + Z", "Phone",
                                                                 "Volume & brightness, SUPER + ALT + A"]),
                       JSON.stringify(named))
            root.check(root.tag("the menu is a named menu of named items"),
                       m && m.Accessible.role === Accessible.PopupMenu && String(m.Accessible.name) !== ""
                       && rows.length === 4
                       && rows.every(r => r.Accessible.role === Accessible.MenuItem && String(r.Accessible.name) !== ""),
                       JSON.stringify(rows.map(r => r.Accessible.name)))
            const tasks = rows.find(r => r.modelData.key === "kanban")
            if (tasks) tasks.activated()
        },
        function () {
            root.check(root.tag("the menu opens Tasks"), Popups.dashboardPage === "kanban", Popups.dashboardPage)
            root.noteHeight()
            Popups.dashboardPage = "stats"
        },
        function () {},
        function () {
            root.noteHeight()
            const hs = Object.keys(root.heights).map(k => root.heights[k])
            root.check(root.tag("the panel is one height on every tab"),
                       hs.length === 4 && hs[0] > 0 && hs.every(h => h === hs[0]), JSON.stringify(root.heights))
            root.reachable("System", "powerProfileLink")
            const link = root.find(dash.contentItem, x => x.objectName === "powerProfileLink")
            const pills = root.find(dash.contentItem, x => x.powerProfileService !== undefined && x.visible)
            root.check(root.tag("System's power profile is a row that goes to Settings"),
                       link && root.shown(link) && pills === null)
            if (link) link.activated()
        },
        function () {
            root.check(root.tag("…and it opens Settings → Power"), NexusState.page === "power" && NexusState.open,
                       NexusState.page)
            NexusState.page = "firewall"
        },
        function () {
            const n = root.nav()
            const cur = n ? n.list.find(e => n._isCurrent(e, -1)) : null
            root.check(root.tag("a deep link to an Advanced page unfolds Advanced"),
                       n && n.advancedShown && cur && cur.id === "firewall", cur ? cur.title : "none")
            NexusState.page = "remote-pair"
        },
        function () {
            const n = root.nav()
            const cur = n ? n.list.find(e => n._isCurrent(e, -1)) : null
            root.reachable("Devices", "devicesSwitch")
            const sw = root.find(host, x => x.objectName === "devicesSwitch")
            root.check(root.tag("Pair a device lights Devices, and says where the paired list is"),
                       cur && cur.title === "Devices" && sw && root.shown(sw) && sw.Accessible.name === "Paired devices",
                       cur ? cur.title : "none")
            if (n) n.query = "dnd"
        },
        function () {
            const n = root.nav()
            const first = n && n.list.length > 0 ? n.list[0] : null
            root.check(root.tag("the settings search finds Do Not Disturb for \"dnd\""),
                       first && first.title === "Do Not Disturb" && first.id === "layout",
                       first ? first.title + " on " + first.id : "nothing")
            if (first) n._choose(first)
        },
        function () {},
        function () {
            const page = host.pageItem("layout")
            const f = page ? root.navFlick(page) : null
            const row = page ? root.find(page, x => x.label === "Do Not Disturb") : null
            const y = row && f ? row.mapToItem(f, 0, 0).y : -1
            const dr = page ? root.find(page, x => x.objectName === "declutterRow") : null
            const dsw = dr ? root.find(dr, x => x !== dr && x.activeFocusOnTab === true) : null
            root.reachable("Layout", "the Declutter shell switch", dsw)
            root.check(root.tag("…and opens Layout & Behavior at it"),
                       NexusState.page === "layout" && f && f.contentY > 0 && y >= 0 && y < f.height,
                       "page " + NexusState.page + ", scrolled " + (f ? Math.round(f.contentY) : "?") + ", row at " + Math.round(y))
            // Settings took the Dashboard's place: close it and bring Home back.
            NexusState.close()
            Popups.dashboardScreen = root.scr.name
            Popups.dashboardPage = "home"
            Popups.dashboardOpen = true
            SettingsService.set("declutterShell", false)
        },
        function () {},
        function () {
            const g = root.grid()
            const now = root.labels(g)
            root.check(root.tag("off again: every tile is back in its own order"),
                       JSON.stringify(now.slice(0, root.baseline.length)) === JSON.stringify(root.baseline)
                       && now.indexOf("Notepad") >= 0,
                       JSON.stringify(now))
            const bar = root.tabBar()
            root.check(root.tag("off again: the tab bar is as it was"),
                       bar && JSON.stringify(bar.model.map(t => t.key)) === JSON.stringify(root.baselineTabs))
            const n = root.nav()
            root.check(root.tag("off again: the settings list is every page"),
                       n && n.list.length === PageRegistry.pages.length)
            const ct = root.clockTabs()
            root.check(root.tag("off again: the clock card has its tabs"), ct && ct.visible)
            SettingsService.set("declutterShell", true)
        },
        function () {},
        function () { root.checkOn("on again") },

        // ── The More menu's panel row, and the arrows beside More ─────────
        function () {
            Popups.dashboardPage = "agents"
            const bar = root.tabBar()
            const r = bar ? bar.stepKey(Qt.Key_Left) : false
            root.check(root.tag("from Agents (on More), Left goes to the tab before More, not from the first"),
                       r && Popups.dashboardPage === "launcher", Popups.dashboardPage)
            Popups.dashboardPage = "agents"
            if (bar) bar.stepKey(Qt.Key_Right)
            root.check(root.tag("…and Right does not go to System"),
                       Popups.dashboardPage !== "stats" && Popups.dashboardPage !== "agents", Popups.dashboardPage)
            Popups.dashboardPage = "agents"
            if (bar) bar.actionTriggered("more")
        },
        function () {
            const m = root.find(dash.contentItem, x => x.objectName === "dashMoreMenu")
            const q = m ? root.find(m, x => x.objectName === "dashMore-quick") : null
            root.check(root.tag("the menu has the volume and brightness panel"), q !== null && root.shown(q))
            if (q) q.activated()
        },
        function () {
            root.check(root.tag("…and opens it, as quick-toggle does"),
                       Popups.quickOpen && !Popups.dashboardOpen, "quick " + Popups.quickOpen)
            root.backHome()
        },
        function () {},

        // ── Switched off and on in the middle of things ──────────────────
        function () {
            Popups.dashboardPage = "agents"
            SettingsService.set("declutterShell", false)
        },
        function () {},
        function () {
            const bar = root.tabBar()
            const b = root.find(dash.contentItem, x => x.family === "centerBloom")
            root.check(root.tag("off while on Agents: Agents stays the page, with its own tab selected"),
                       Popups.dashboardPage === "agents" && bar && bar.currentIndex >= 0
                       && bar.model[bar.currentIndex].key === "agents",
                       Popups.dashboardPage + " / " + (bar && bar.currentIndex >= 0 ? bar.model[bar.currentIndex].key : "none"))
            root.check(root.tag("…and the panel is not blank"), b && b.result.bounds.h > 0)
            SettingsService.set("declutterShell", true)
        },
        function () {},
        function () {
            const bar = root.tabBar()
            root.check(root.tag("on again while on Agents: More is the selected slot"),
                       Popups.dashboardPage === "agents" && bar && bar.currentIndex >= 0
                       && bar.model[bar.currentIndex].key === "more")
            NexusState.page = "firewall"
            SettingsService.set("declutterShell", false)
        },
        function () {},
        function () {
            const n = root.nav()
            const cur = n ? n.list.find(e => n._isCurrent(e, -1)) : null
            root.check(root.tag("off on an Advanced page: the page stays, and is the selected row"),
                       NexusState.page === "firewall" && cur && cur.id === "firewall", cur ? cur.id : "none")
            SettingsService.set("declutterShell", true)
        },
        function () {},
        function () {
            const n = root.nav()
            const cur = n ? n.list.find(e => n._isCurrent(e, -1)) : null
            root.check(root.tag("on on an Advanced page: Advanced unfolds to show it"),
                       n && n.advancedShown && cur && cur.id === "firewall", cur ? cur.id : "none")
            NexusState.page = "layout"
            if (n) { n.query = "notif"; n._hit = 0 }
        },
        function () {
            const n = root.nav()
            const before = NexusState.page
            const handled = n ? n.stepKey(Qt.Key_Down) : false
            root.check(root.tag("searching, Down moves to the next result and leaves the page alone"),
                       handled && n._hit === 1 && NexusState.page === before, "hit " + (n ? n._hit : "?") + ", page " + NexusState.page)
            SettingsService.set("declutterShell", false)
        },
        function () {},
        function () {
            const n = root.nav()
            const cur = n ? n.list.find(e => n._isCurrent(e, -1)) : null
            root.check(root.tag("off mid-search: the search is gone and the list is every page, the current one selected"),
                       n && n.query === "" && n.list.length === PageRegistry.pages.length && cur && cur.id === NexusState.page,
                       n ? "query '" + n.query + "', " + n.list.length + " rows, current " + (cur ? cur.id : "none") : "no list")
            SettingsService.set("declutterShell", true)
        },
        function () {},

        // ── The shortcut sheet ───────────────────────────────────────────
        // run-declutter-test.sh writes an rc.xml whose generated region binds
        // W-slash to cheatsheet-toggle, W-v to clipboard-toggle and W-A-a to
        // clipboard-toggle as well (quick-toggle's key on another action),
        // with W-t outside it: on labwc the sheet lists a combination when the
        // region binds it to that row's action, and nothing else.
        function () { Popups.closeAll(); NexusState.close(); Popups.cheatSheetOpen = true },
        function () {},
        function () {
            const sh = sheetLoader.item
            const combos = sh ? [].concat(...sh.sections.map(g => g.rows.map(r => r.combo))) : []
            root.check(root.tag("on labwc the sheet lists what rc.xml's region binds to that action, and only that"),
                       JSON.stringify(combos.slice().sort()) === JSON.stringify(["SUPER + SLASH", "SUPER + V"]), JSON.stringify(combos))
            Popups.notificationsOpen = true
        },
        function () {
            root.check(root.tag("a shell surface opening closes the sheet (not left open over it)"),
                       !Popups.cheatSheetOpen)
            Popups.closeAll()
            Popups.cheatSheetOpen = true
        },
        function () { Popups.closeAll() },
        function () {
            root.check(root.tag("Popups.closeAll() closes the sheet"), !Popups.cheatSheetOpen)
            Popups.cheatSheetOpen = true
        },
        function () { LockState.locked = true },
        function () {
            root.check(root.tag("the session locking closes the sheet"), !Popups.cheatSheetOpen)
            LockState.locked = false
        },
        function () {
            root.check(root.tag("…and it is not there again after the unlock"), !Popups.cheatSheetOpen)
        },
        // Settings already up when the sheet opens: nothing it watches can
        // change for the lock, so the lock needs its own handler.
        function () { NexusState.open = true; Popups.cheatSheetOpen = true },
        function () {
            root.check(root.tag("the sheet opens over Settings already up (not closed by it)"), Popups.cheatSheetOpen)
            LockState.locked = true
        },
        function () {
            root.check(root.tag("with Settings up, locking still closes the sheet"), !Popups.cheatSheetOpen)
            LockState.locked = false
        },
        function () {
            root.check(root.tag("…and it is not there after the unlock"), !Popups.cheatSheetOpen)
            NexusState.open = false
        },
        function () {}
    ].concat(root.jumpSteps())

    // Every settings-search entry lands on something: a section or row its
    // page has (CfgScroll.jumpTo), or, with `jump: ""`, the page itself.
    function jumpSteps() {
        const pages = []
        for (const e of Search.SETTINGS) if (pages.indexOf(e.page) < 0) pages.push(e.page)
        const out = []
        for (const pg of pages) {
            out.push(function () { NexusState.page = pg })
            out.push(function () {})
            out.push(function () {
                const it = host.pageItem(pg)
                for (const e of Search.SETTINGS.filter(x => x.page === pg)) {
                    const target = e.jump !== undefined ? e.jump : e.name
                    if (target === "") {
                        root.check(root.tag("search \"" + e.name + "\" opens " + pg), it !== null && NexusState.page === pg)
                        continue
                    }
                    const hit = it && typeof it.jumpTo === "function" ? it.jumpTo(target) : false
                    root.check(root.tag("search \"" + e.name + "\" lands on \"" + target + "\" in " + pg), hit === true)
                }
            })
        }
        return out
    }
    property int stepAt: 0

    Component.onCompleted: {
        Popups.dashboardScreen = root.scr.name
        Popups.dashboardPage = "home"
        Popups.dashboardOpen = true
    }
    Timer {
        // The settings file loads and Home is built before the first step.
        interval: root.stepAt === 0 ? 3500 : 500
        running: true; repeat: true
        onTriggered: {
            if (root.stepAt < root.steps.length) {
                root.steps[root.stepAt]()
                root.stepAt++
                return
            }
            console.log("declutter " + root.mode + ": passed=" + root.passed + " failed=" + root.failed)
            Qt.quit()
        }
    }
}
