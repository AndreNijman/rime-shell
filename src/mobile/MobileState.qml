pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Wayland
import "../"
import "../services"
import "gestures.js" as Gestures

// ─────────────────────────────────────────────────────────────────────────────
// MobileState — what is in front, and every move between home, an app, the
// switcher and the shade.
//
//   view   "home" | "app" | "switcher": where the phone is, or is going
//   lift   0 the app fills the screen, 1 it is a card in the switcher
//   home   0 .. 1, how much of the home screen is there
//   shade, drawer   0 closed, 1 open
//
// Each of them is a spring (Glide): a finger holds it, letting go picks a target
// (gestures.js) and it runs there at the finger's speed. Everything is drawn by one
// full-screen layer (MobileStage), which is mapped only while `stageUp`: with
// an app in front and nothing moving, the shell draws two thin bars and the
// compositor is left alone with the app.
//
// Only wlr-foreign-toplevel-management is used to list, raise and close apps,
// so this works on any compositor that has it.
// ─────────────────────────────────────────────────────────────────────────────
Singleton {
    id: root

    property string view: "home"
    readonly property real lift: Math.max(0, _lift.value)
    readonly property real home: Math.max(0, Math.min(1, _home.value))
    readonly property real homeSize: 0.94 + 0.06 * root.home
    readonly property real slide: _slide.value      // the cards' sideways offset under a finger, px
    readonly property real shade:  Math.max(0, Math.min(1, _shade.value))
    readonly property real drawer: Math.max(0, Math.min(1, _drawer.value))
    // At rest once what is left is under a pixel.
    readonly property Glide _lift:   Glide { role: "release"; value: 1; target: 1; epsilon: 0.002; onSettled: root._settled() }
    readonly property Glide _home:   Glide { role: "release"; value: 1; target: 1; epsilon: 0.002; onSettled: root._settled() }
    readonly property Glide _slide:  Glide { role: "release"; epsilon: 0.5; onSettled: root._settled() }
    readonly property Glide _shade:  Glide { role: "release"; epsilon: 0.001 }
    readonly property Glide _drawer: Glide { role: "release"; epsilon: 0.001 }
    property bool gesturing: false
    property bool touching: false   // a finger is on the pill's strip, moving or not
    property string sheet: ""       // "" | "wifi" | "bluetooth" | "power" | "app"
    property var sheetApp: null     // the desktop entry the "app" sheet is about

    // The app id of what the person is using, from the moment it starts to open;
    // "" at home, in the switcher, while locked and while the screen is off.
    readonly property string using: LockState.locked || IdleDimService.idleState === "off" ? ""
                                    : root.launching !== null ? root.launching.entry.id
                                    : root.view === "app" && root.current !== null ? root.current.appId : ""

    // A film: nothing of the shell's covers it but the pill, faintly.
    readonly property bool film: root.view === "app" && root.current !== null && root.current.fullscreen

    readonly property bool moving: root._going || _reveal.running || _arrive.running
    readonly property bool stageUp: root.view !== "app" || root.gesturing || root.touching || root.moving
                                    || root.shade > 0 || root.sheet !== "" || root.launching !== null || root.pressing
    property bool pressing: false   // one of the buttons at the bottom is, on the stage: it stays for that

    // ── Open apps, the one last used first ──────────────────────────────────
    property var recents: []
    // Which card is centred. With an app in front that is the app, and 0 but
    // for the seconds after a change of app along the pill (_order).
    property int index: 0
    readonly property var current: root.recents[root.index] ?? null

    function entryFor(top) {
        if (!top || !top.appId) return null
        return DesktopEntries.byId(top.appId) ?? DesktopEntries.heuristicLookup(top.appId)
    }
    function nameFor(top) {
        const e = root.entryFor(top)
        return e ? e.name : (top ? top.title || top.appId || "" : "")
    }
    function runningFor(entry) {
        for (const t of root.recents)
            if (root.entryFor(t) === entry) return t
        return null
    }

    function _raise(top) {
        if (root.recents[0] === top) return
        root.recents = [top].concat(root.recents.filter(t => t !== top))
    }

    // Each app as it last looked, for its card. The compositor hands out the
    // picture of the screen, not of a window, so it is taken as the app is left
    // (AppShot). In memory only, and gone with the app.
    property var _shots: []         // { top, url, drop() }
    property int shotsRevision: 0
    function shotFor(top) {
        root.shotsRevision
        for (const s of root._shots) if (s.top === top) return s.url
        return ""
    }
    function keepShot(shot) {
        root._dropShot(shot.top)
        if (root.recents.indexOf(shot.top) >= 0) root._shots.push(shot)
        else shot.drop()
        root.shotsRevision += 1
    }
    function _dropShot(top) {
        for (const s of root._shots) if (s.top === top) s.drop()
        root._shots = root._shots.filter(s => s.top !== top)
    }

    readonly property Instantiator _windows: Instantiator {
        model: ToplevelManager.toplevels
        delegate: QtObject {
            required property var modelData
        }
        onObjectAdded: (i, o) => root._opened(o.modelData)
        onObjectRemoved: (i, o) => root._closed(o.modelData)
    }
    function _opened(top) {
        // A dialog belongs to its app's card.
        if (top.parent) return
        // labwc takes a window of a fixed size for a dialog, and leaves it small.
        if (!top.maximized && !top.fullscreen) top.maximized = true
        // An app that opens itself while the person is elsewhere waits in the
        // switcher instead of taking the screen.
        root._commit()
        if (root._due !== null && root.entryFor(top) === root._due.entry) root._due = null
        const asked = root._askedFor()
        if (asked) {
            // With no entry it has no icon to come up as.
            if (root.view === "home" && root.entryFor(top)) root._late = { entry: root.entryFor(top), from: root._middle, until: root._asked.until }
            root._asked = null
            root.setShade(false)
        }
        if (root._late !== null && root.entryFor(top) === root._late.entry) root._arrivedLate()
        const taking = root.launching !== null || root.view === "app"
        root.recents = taking || root.recents.length === 0
            ? [top].concat(root.recents)
            : [root.recents[0], top].concat(root.recents.slice(1))
        if (root.launching !== null) root._launched(top)
        else if (root.view === "app") top.activate()
        else if (asked && !LockState.locked) root.openApp(top)
    }
    // An answer to a notification may open an app, or raise one that is open:
    // that is the person's doing, so it comes to the front from home as well. It
    // holds until it has, or the person has gone on to something else.
    property var _asked: null       // { until }
    function expect() { root._asked = { until: Date.now() + 8000 } }
    function _askedFor() { return root._asked !== null && Date.now() < root._asked.until }
    function _closed(top) {
        const at = root.recents.indexOf(top)
        const front = root.view === "app" && at === root.index
        root.recents = root.recents.filter(t => t !== top)
        if (at >= 0 && at < root.index) root.index -= 1
        root._dropShot(top)
        if (root.index > 0 && root.index >= root.recents.length) {
            root.centreOn(root.recents.length - 1)
            if (root.view === "switcher") root.settleSlide()
        }
        if (front) { _order.stop(); root.index = 0 }
        if (front && root.launching === null) root.goHome()
        else if (root.view === "switcher" && root.recents.length === 0) root.goHome()
    }
    readonly property Connections _active: Connections {
        target: ToplevelManager
        // An app that closes gives the focus to the one under it before it is
        // gone. Asked after both: that is home then, not the app under it.
        function onActiveToplevelChanged() { Qt.callLater(root._activated) }
    }
    function _activated() {
        const t = ToplevelManager.activeToplevel
        if (!t || root.recents.indexOf(t) < 0) return
        if (root._askedFor() && root.launching === null && (root.view !== "app" || t !== root.current)) { root._asked = null; root.openApp(t); return }
        if (root.view !== "app" || t === root.current) return
        if (Date.now() - root._landedAt < 500) { root._insist(); return }
        // An app raised another one (a link opened in the browser).
        if (!root.moving && !root.gesturing) {
            _order.stop()
            root._raise(t)
            root.index = 0
        }
    }

    // ── Moves ───────────────────────────────────────────────────────────────
    // up, side: the finger's speed as it let go, in screens per second.
    property bool _going: false
    function _go(view, up, side) {
        root._land()
        root.view = view
        root.gesturing = false
        root._going = true
        _lift.run(view === "app" ? 0 : 1, up === undefined ? undefined : up / root.liftReach)
        _home.run(view === "home" ? 1 : 0)
        _slide.run(0, side === undefined ? undefined : side * Phone.width)
        root._settled()
    }
    function _settled() {
        if (!root._going || root.gesturing || _lift.running || _home.running || _slide.running) return
        root._going = false
        root._land()
        root._landedAt = Date.now()
        root._insist()
    }
    // The compositor gives the focus back to the app it had before as the stage
    // lets go of it. When that comes after the new app was raised, the new one
    // is asked for again.
    property real _landedAt: 0
    function _insist() {
        if (root.view === "app" && root.current && root.launching === null && ToplevelManager.activeToplevel !== root.current)
            root.current.activate()
    }
    // The card that grew is the app in front now.
    function _land() {
        if (root.view !== "app" || _order.running) return
        const top = root.recents[root.index]
        if (top) root._raise(top)
        root.index = 0
    }
    // Going from app to app along the pill, the order holds for three seconds:
    // right and right again is two apps back, and left returns.
    readonly property Timer _order: Timer { interval: 3000; onTriggered: if (!root.gesturing && !root._going) root._land(); else restart() }
    function _commit() { _order.stop(); root._land() }

    // One card's width of travel, and the strip centred on another card without
    // a jump: the offset it had is given back to `slide`, which runs out to 0.
    readonly property real pitch: Phone.width * (1 - 0.3 * Math.min(1, root.lift)) + Phone.theme.px(16)
    function centreOn(i) {
        const to = Math.max(0, Math.min(root.recents.length - 1, i))
        _slide.shift(-(to - root.index) * root.pitch)
        root.index = to
    }
    function dragSlide(v) { _slide.hold(v) }
    function settleSlide(speed) { _slide.run(0, speed) }

    // The cards are drawn while something about them is moving or being chosen,
    // never over an app that is simply in front.
    readonly property bool cards: root.launching === null && root.recents.length > 0
                                  && (root.view !== "app" || root.gesturing || root._going)

    // The icon an app goes into on its way home, and comes out of: { top, x, y,
    // size }, or null for one that has none on the home screen.
    property var landing: null
    property var iconOf: null       // HomeView: an entry's icon there, or null
    function _aim(top) {
        const at = top && root.iconOf && root.drawer === 0 ? root.iconOf(root.entryFor(top)) : null
        root.landing = at ? { top: top, entry: root.entryFor(top), x: at.x, y: at.y, size: at.width } : null
    }

    signal leaving()
    function _leave() { if (root.view === "app" && !root.gesturing && root.launching === null) root.leaving() }
    function goHome(up) {
        root._commit()
        root._leave()
        if (root.view !== "home") root._aim(root.view === "app" && root.launching === null ? root.current : null)
        root.closeSheet()
        root.setDrawer(false)
        root.setShade(false)
        OskService.hide()
        root._go("home", up)
    }
    function openSwitcher(up) {
        root._commit()
        if (root.recents.length === 0) { root.goHome(); return }
        root._leave()
        if (root.view === "home") root._aim(root.recents[0])
        root.setDrawer(false)
        root.setShade(false)
        OskService.hide()
        root._go("switcher", up)
    }
    function toggleSwitcher() {
        if (root.view === "switcher" && root.recents[root.index]) root.openApp(root.recents[root.index])
        else root.openSwitcher()
    }
    function openApp(top) { root._commit(); root._open(top) }
    // The app `by` cards along: older ones are ahead, newer behind.
    function _beside(by, up, side) {
        const top = root.recents[root.index + by]
        if (!top) { root.stay(up, side); return }
        _order.restart()
        Haptics.play("tick")
        root._open(top, up, side)
    }
    function _open(top, up, side) {
        const i = root.recents.indexOf(top)
        if (i < 0) return
        const out = root.view === "home"
        root.closing = null
        if (out) root._aim(top)
        root.setDrawer(false)
        root.setShade(false)
        root.closeSheet()
        root.centreOn(i)
        if (out && root.landing) root.dragSlide(0)      // it comes from its icon, not from the side
        if (top.minimized) top.minimized = false
        top.activate()
        root._go("app", up, side)
    }
    // Back to the app the finger never quite left.
    function stay(up, side) { root._go(root.view, up, side) }

    // ── Starting an app ─────────────────────────────────────────────────────
    // A card with its icon covers the wait, from the tile that was touched to
    // the app's first window. It is a spring like the rest: the pill can take
    // hold of it on its way, and it goes back into the tile it came from.
    property var launching: null    // { entry, from: rect }
    property var closing: null      // the same, given up and on its way back; fades: its tile is gone
    readonly property real grow: Math.max(0, Math.min(1, _grow.value))      // 0 at the tile, 1 full screen
    property real cover: 1          // its opacity, once the app is behind it
    property string notice: ""
    property bool _drawn: false     // the app's window is there, and has had time to draw
    property real _held: 1          // how far it was as the pill took it
    // Started and not seen yet: tapped again, the same one is waited for.
    property var _due: null         // { entry, until }
    // Given up on by the shell, not by the person: if its window comes after all
    // and nothing else was done since, it opens as it would have.
    property var _late: null        // { entry, from, until }

    // Rime Apps, where the phone has it, and a way in: "show", kind, id, or
    // "search", words.
    readonly property var store: DesktopEntries.applications.values.find(e => e.id === "org.rimeos.Apps") ?? null
    function openStore(args) {
        if (!root.store || root.launching !== null) return
        const command = root.store.command.concat(args), top = root.runningFor(root.store)
        root.closeSheet()
        if (top) { Quickshell.execDetached(command); root.openApp(top) } else root.launch(root.store, undefined, command)
    }
    readonly property rect _middle: Qt.rect(Phone.width / 2, Phone.height / 2, 0, 0)
    // `command` in the place of the entry's own.
    function launch(entry, from, command) {
        if (!entry || root.launching !== null) return
        const top = root.runningFor(entry)
        if (top) { root.openApp(top); return }
        const due = root._due !== null && root._due.entry === entry && Date.now() < root._due.until
        const back = root.closing !== null && root.closing.entry === entry && !root.closing.fades ? root.closing : null
        OskService.hide()
        root.notice = ""
        root._late = null
        _reveal.stop()
        root.cover = 1
        root._drawn = false
        if (!back) _grow.hold(0)
        root.closing = null
        root.launching = back ?? { entry: entry, from: from ?? root._middle, fades: false }
        _grow.run(1, back ? undefined : 4)
        _launchCap.restart()
        if (due) return
        LauncherState.recordLaunch(entry.id)
        root._due = { entry: entry, until: Date.now() + _launchCap.interval }
        if (command) Quickshell.execDetached(command)
        // In this very process: its program would only find that out, in three starts.
        else if (entry.id === "org.rimeos.Settings") root.settingsAsked("")
        else if (!DesktopExec.launch(entry)) root._launchFailed()
    }
    function openById(id) {
        const e = DesktopEntries.byId(id)
        if (!e || LockState.locked) return false
        root.closeSheet()
        root.setShade(false)
        root.launch(e)
        return true
    }
    function say(text) { root.notice = text; _notice.restart() }
    function _launchFailed() {
        if (root.launching === null) return
        const l = root.launching
        root.cancelLaunch()
        root.say(l.entry.name + " did not open")
    }
    function _launchSlow() {
        if (root.launching === null) return
        const l = root.launching
        root.cancelLaunch()
        root.say(l.entry.name + " has not opened yet")
        root._late = { entry: l.entry, from: l.from, until: Date.now() + 60000 }
    }
    function _arrivedLate() {
        const l = root._late
        root._late = null
        root.notice = ""
        if (Date.now() > l.until || root.view !== "home" || root.launching !== null || LockState.locked) return
        _reveal.stop()
        root.cover = 1
        root._drawn = false
        root.closing = null
        _grow.hold(0)
        root.launching = { entry: l.entry, from: l.from, fades: false }
        _grow.run(1, 4)
    }
    // The person has gone on to something else.
    readonly property bool _elsewhere: root.touching || root.gesturing || root.drawer > 0 || root.shade > 0 || root.sheet !== "" || root.view !== "home"
    on_ElsewhereChanged: if (root._elsewhere) { root._late = null; root._asked = null }
    // Given up: tapped again, it is started again.
    function cancelLaunch() { root._due = null; root._putBack(); root.goHome() }
    function _putBack(up) {
        _launchCap.stop()
        _drawnSoon.stop()
        root.closing = { entry: root.launching.entry, from: root.launching.from, fades: root.drawer > 0 }
        root.launching = null
        _grow.run(0, up === undefined ? undefined : -Math.max(0, up))
        root._grown()
    }
    function _launched(top) {
        _launchCap.stop()
        top.activate()
        root.index = 0
        _drawnSoon.restart()
    }
    readonly property Timer _drawnSoon: Timer { interval: 80; onTriggered: { root._drawn = true; root._grown() } }
    readonly property Glide _grow: Glide { epsilon: 0.002; onValueChanged: root._grown(); onSettled: root._grown() }
    // The card fills the screen, but for a tail nobody sees, and the app is behind it.
    function _grown() {
        if (root.closing !== null && root.grow < 0.01) { root.closing = null; return }
        if (root.launching !== null && root._drawn && root.grow > 0.98 && root.view !== "app" && !root.gesturing && !_reveal.running)
            _reveal.restart()
    }
    readonly property SequentialAnimation _reveal: SequentialAnimation {
        ScriptAction { script: {
            root.view = "app"
            _lift.hold(0)
            _home.hold(0)
            _drawer.hold(0)
            root.drawerClosed()
        } }
        NumberAnimation { target: root; property: "cover"; to: 0; duration: Motion.fadeOut }
        ScriptAction { script: root.launching = null }
    }
    // An app that shows nothing: some have no window at all.
    readonly property Timer _launchCap: Timer { interval: 15000; onTriggered: root._launchSlow() }
    readonly property Timer _notice: Timer { interval: 4000; onTriggered: root.notice = "" }

    // ── Shade, drawer, sheets ───────────────────────────────────────────────
    // speed: screens per second, towards open.
    readonly property real shadeReach: Phone.theme.px(Gestures.SHADE_PULL) / Phone.height
    readonly property real drawerReach: 0.5
    readonly property real _tall: Phone.height / Phone.theme.scale
    property bool shadeLow: false           // it grew out of the bottom edge, where it was held
    function setShade(open, speed) { if (open && root.shade === 0) root.shadeLow = false
                               _shade.run(open ? 1 : 0, speed === undefined ? undefined : speed / root.shadeReach)
                               Popups.notificationsOpen = open
                               if (open) OskService.hide() }
    // A sheet lies over the shade: it goes first.
    function toggleShade() {
        const open = root.sheet !== "" || !root.shadeOpen
        const low = root.shade === 0 || root.shadeLow
        root.closeSheet(); root.setShade(open)
        root.shadeLow = low
    }
    // Pushed back up by this many screens: its edge stays with the finger.
    function pushShade(up) {
        root.shadeLow = false
        // Never quite shut under a finger: the window would let go of it.
        root.dragShade(Math.max(0.01, Gestures.shadeAt(root._tall * (1 - Math.max(0, up)), root._tall)))
    }
    function letShade(open, speed) { root.setShade(open, speed * root._tall / Gestures.shadeSlope(root.shade, root._tall) * root.shadeReach) }
    function setDrawer(open, speed) { _drawer.run(open ? 1 : 0, speed === undefined ? undefined : speed / root.drawerReach)
                               if (!open) root.drawerClosed() }
    function dragShade(v)  { if (root.shade === 0) root.shadeLow = false; _shade.hold(Math.max(0, Math.min(1, v))) }
    function dragDrawer(v) { _drawer.hold(Math.max(0, Math.min(1, v))) }
    readonly property bool shadeOpen:  _shade.target === 1
    readonly property bool drawerOpen: _drawer.target === 1
    // On its way out, a panel takes no more touches: the next tap is meant for
    // what is under it.
    readonly property bool shadeLeaving:  _shade.running && _shade.target === 0
    readonly property bool drawerLeaving: _drawer.running && _drawer.target === 0
    signal drawerClosed()
    signal searchAsked()
    signal settingsAsked(string page)

    function openSheet(name, app) { root.sheetApp = app ?? null; root.sheet = name }
    function closeSheet() { root.sheet = "" }

    // ── The navigation pill's finger ────────────────────────────────────────
    // What it moves: "app", the "shade" it pushes back up, the "drawer" it pulls
    // out of home, or "" for nothing until it is let go.
    property string _navOf: ""
    // Where it all was as the finger came: still on its way, it goes on from there.
    property real _lift0: 0
    property real _slide0: 0
    function navBegin() {
        if (root.launching !== null && root.view !== "app") {
            // The card of an app that is opening shrinks under the finger.
            root._navOf = "launch"
            root._held = root.grow
            _grow.hold(root.grow)
            root.gesturing = true
            return
        }
        if (_reveal.running) { _reveal.stop(); root.launching = null }      // it is there, only not quite clear
        root._navOf = root.sheet !== "" ? "" : root.shade > 0 && !root.shadeLeaving ? "shade" : root.view === "app" ? "app"
                    : root.view === "home" && root.drawer < 1 && !root.drawerOpen ? "drawer" : ""
        root._lift0 = root.lift
        root._slide0 = root.slide
        _lift.hold(root.lift)
        _home.hold(root.home)
        root.dragSlide(root.slide)
        root._going = false
        root.gesturing = true
    }
    function navMove(up, side) {
        if (!root.gesturing) return
        if (root._navOf === "shade") root.pushShade(up)
        else if (root._navOf === "drawer") root.dragDrawer(up / root.drawerReach)
        else if (root._navOf === "launch") _grow.hold(root._held * (1 - 0.6 * Math.max(0, Math.min(1.15, up / root.liftReach))))
        if (root._navOf !== "app") return
        _lift.hold(Math.max(0, Math.min(1.15, root._lift0 + up / root.liftReach)))
        // With no app on that side it only gives a little.
        root.dragSlide(root._slide0 + (root.recents[root.index + (side > 0 ? 1 : -1)] ? side : side * 0.2) * Phone.width)
    }
    // It stopped on its way up. From home that is the switcher, so the drawer it
    // was pulling goes back at once.
    function navPaused() {
        if (root._navOf !== "drawer" || root.recents.length === 0) return
        root._navOf = ""
        root.setDrawer(false)
    }
    readonly property real liftReach: 0.3
    function navEnd(verdict, up, side) {
        if (!root.gesturing) return
        if (root._navOf === "launch" && root.launching !== null) {
            root.gesturing = false
            if (verdict === "home" || verdict === "switcher") {
                root._putBack(up)
                if (verdict === "home") root.goHome(up); else root.openSwitcher(up)
            } else {
                _grow.run(1, up === undefined ? undefined : -up)
                root._grown()
            }
            return
        }
        if (root.sheet !== "")    { root.gesturing = false; if (verdict !== "stay") root.closeSheet(); return }
        // The last of its way out is not it being open: the finger means what is under it.
        if (root.shade > 0 && !root.shadeLeaving) { root.gesturing = false; if (up === undefined) root.setShade(verdict === "stay"); else root.letShade(verdict === "stay", -up); return }
        switch (verdict) {
        case "home":     root.goHome(up); break
        case "switcher": root.openSwitcher(up); break
        case "drawer":   root.gesturing = false
                         root.setDrawer(!root.drawerOpen, root.drawerOpen ? undefined : up)
                         break
        case "older":    root._beside(1, up, side); break
        case "newer":    root._beside(-1, up, side); break
        default:         if (root._navOf === "drawer") root.setDrawer(false, up)
                         root.stay(up, side)
        }
    }

    // ── Back ────────────────────────────────────────────────────────────────
    // The top thing of the shell's own goes first; then it is the app's, as the
    // key it knows for it (gestures.js). It never closes an app.
    readonly property bool canGoBack: OskService.open || root.sheet !== "" || root.shade > 0 || root.drawer > 0
                                      || root.launching !== null || root.view === "switcher"
    function back() {
        if (OskService.open) OskService.hide()
        else if (root.sheet !== "") root.closeSheet()
        else if (root.shade > 0 && !root.shadeLeaving) root.setShade(false)
        else if (root.launching !== null) root.cancelLaunch()
        else if (root.drawer > 0 && !root.drawerLeaving) root.setDrawer(false)
        else if (root.view === "switcher") root.goHome()
        else if (root.view === "app" && root.current) {
            // What has the keyboard: a question or a file picker lies over its app
            // and is a window of its own.
            const top = ToplevelManager.activeToplevel ?? root.current
            const k = BackKeys.keyFor(top.appId)
            OskService.key(k[0], k.slice(1))
        }
    }

    // The lock covers everything; what was half open is closed under it.
    readonly property Connections _lock: Connections {
        target: LockState
        function onLockStarting() {
            root.closeSheet()
            root.setShade(false)
            OskService.hide()
        }
        // Only once the lock is what is seen, so that nobody sees it go.
        function onLockSecureChanged() {
            if (LockState.lockSecure) { if (root.view === "home") root._arrive.hold(1) }
            else if (root.view === "home") root._arrive.run(0)
            else root._arrive.hold(0)
        }
    }
    // Home, out of the lock: 1 as the PIN pad looked, 0 home. Home takes touches
    // all the while.
    readonly property real arriving: Math.max(0, Math.min(1, root._arrive.value))
    readonly property Glide _arrive: Glide { role: "release"; epsilon: 0.002 }

    // What a boot test asks for (MobileIpc).
    property bool ready: false
    function status() {
        return JSON.stringify({
            ready: root.ready, view: root.view, moving: root.moving, stage: root.stageUp,
            shade: Math.round(root.shade * 100) / 100, drawer: Math.round(root.drawer * 100) / 100,
            sheet: root.sheet, apps: root.recents.map(t => t.appId), index: root.index,
            front: root.view === "app" && root.current ? root.current.appId : "",
            launching: root.launching !== null, icon: root.landing !== null, keyboard: OskService.open, keyboardReady: OskService.ready,
            notifications: NotificationService.count, cards: MobileNotes.keys.length, quiet: MobileNotes.quiet.length,
            screen: IdleDimService.idleState, brightness: BrightnessService.available, film: root.film, turned: PhoneTurn.turned, dnd: ShellState.dnd,
            locked: LockState.locked, secure: LockState.lockSecure, notice: root.notice
        })
    }
}
