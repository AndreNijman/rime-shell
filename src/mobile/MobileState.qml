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
    // Everything that moves is a spring a finger can take hold of on its way.
    // The app in front, or on its way there or home, is one card: its middle and
    // its width, in px. Its icon is the same card at the size of an icon.
    readonly property real cardX: _x.value
    readonly property real cardY: _y.value
    readonly property real cardW: Math.max(1, _w.value)
    readonly property real full: Math.max(0, Math.min(1, (_w.value - root.tile) / (Phone.width - root.tile)))   // 0 its icon, 1 the screen
    readonly property real slide: _x.value - Phone.width / 2
    readonly property real tile: 62 * Phone.theme.scale
    readonly property real choice: Math.max(0, Math.min(1, _choice.value))      // 1 among the open apps
    // Home behind it: it steps back as an app grows out of it, and is solid all
    // the while; it comes up from below as an app leaves.
    readonly property real home: Math.max(0, Math.min(1, _home.value))
    readonly property real homeSize: 0.92 + 0.08 * root.home
    property bool homeStays: true
    readonly property real homeShown: (root.homeStays ? 1 : Math.min(1, 3 * root.home)) * (1 - root.choice)
    function homeLow(row) { return root.homeStays ? 0 : (20 + 22 * row) * Phone.theme.scale * (1 - root.home) }
    readonly property real shade:  Math.max(0, Math.min(1, _shade.value))
    readonly property real drawer: Math.max(0, Math.min(1, _drawer.value))
    // At rest once what is left is under a pixel.
    readonly property Glide _x:      Glide { role: "appSide";  epsilon: 0.3; onSettled: root._settled() }
    readonly property Glide _y:      Glide { role: "appRise";  epsilon: 0.3; onSettled: root._settled() }
    readonly property Glide _w:      Glide { role: "appWidth"; epsilon: 0.3; onSettled: root._settled(); onValueChanged: if (root.launching !== null) root._grown() }
    readonly property Glide _choice: Glide { role: "choice";   epsilon: 0.002; onSettled: root._settled() }
    readonly property Glide _home:   Glide { role: "homeBack"; value: 1; target: 1; epsilon: 0.001; onSettled: root._settled() }
    readonly property Glide _shade:  Glide { role: "release"; epsilon: 0.001 }
    readonly property Glide _drawer: Glide { role: "release"; epsilon: 0.001 }
    // side, rise, width: which three springs carry the card.
    function _carry(how) { _x.role = how + "Side"; _y.role = how + "Rise"; _w.role = how + "Width" }
    function _hold(x, y, w) { _x.hold(x); _y.hold(y); _w.hold(w) }
    // The screen turned, or everything on it got another size.
    readonly property string _screen: Phone.width + "x" + Phone.height
    on_ScreenChanged: if (root.launching !== null) root._whole()
                      else if (root.view === "switcher") root._hold(Phone.width / 2, Phone.height / 2 - 12 * Phone.theme.scale, 0.7 * Phone.width)
                      else root._hold(Phone.width / 2, Phone.height / 2, Phone.width)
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
            id: one
            required property var modelData
            // The compositor may say a moment later whose dialog it is.
            readonly property Connections _joined: Connections { target: one.modelData; function onParentChanged() { root._joined(one.modelData) } function onScreensChanged() { root._fit(one.modelData) } }
        }
        onObjectAdded: (i, o) => root._opened(o.modelData)
        onObjectRemoved: (i, o) => root._closed(o.modelData)
    }
    // One that opens while the output is off is maximized to labwc, and keeps the size
    // it came with: there was nothing to fill. So it is asked again once there is.
    // One that opened with no output at all belongs to none, and labwc gives it one only
    // when the app has answered to being let go of: asked sooner, nothing happens.
    property var _small: []
    property var _refit: []
    function _fit(top) {
        const at = root._refit.indexOf(top)
        if (at < 0 || top.screens.length === 0) return
        root._refit.splice(at, 1)
        top.maximized = true
    }
    function fillAll() {
        if (IdleDimService.screenIsOff || !Phone.settled) return
        const all = root._small
        root._small = []
        root._refit = root._refit.filter(top => ToplevelManager.toplevels.values.indexOf(top) >= 0)
        for (const top of all)
            if (ToplevelManager.toplevels.values.indexOf(top) >= 0 && !top.fullscreen) { top.maximized = false; root._refit.push(top); root._fit(top) }
    }
    function _opened(top) {
        // A dialog belongs to its app's card.
        if (top.parent) return
        // Android measures the screen with a window of its own as it starts, and
        // closes it again. It is nobody's app, unless it was asked for by name.
        if (top.appId === "Waydroid" && root.launching?.entry.id !== "Waydroid") return
        // labwc takes a window of a fixed size for a dialog, and leaves it small.
        if (!top.maximized && !top.fullscreen) top.maximized = true
        if (IdleDimService.screenIsOff || !Phone.here) root._small.push(top)
        // An app that opens itself while the person is elsewhere waits in the
        // switcher instead of taking the screen.
        root._commit()
        if (root._due !== null && root.entryFor(top) === root._due.entry) root._due = null
        const asked = root._askedFor()
        if (asked) {
            // With no entry it has no icon to come up as.
            if (root.view === "home" && root.entryFor(top)) root._late = { entry: root.entryFor(top), until: root._asked.until }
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
    function _joined(top) {
        if (!top.parent || root.recents.indexOf(top) < 0) return
        if (root.view === "app" && top === root.current && root.recents.indexOf(top.parent) > 0) { root._raise(top.parent); root.index = 0 }
        root.recents = root.recents.filter(t => t !== top)
        root._dropShot(top)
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
        // What is left of the same app is what it was opened over.
        if (front && root.launching === null && root.recents.length > 0 && root.recents[0].appId === top.appId) root.recents[0].activate()
        else if (front && root.launching === null) root.goHome()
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
        const was = root.view, tall = Phone.height, wide = Phone.width
        root.view = view
        root.gesturing = false
        root._going = true
        _choice.run(view === "switcher" ? 1 : 0)
        const vx = side === undefined ? undefined : side * wide, vy = up === undefined ? undefined : -up * tall
        if (view === "home") {
            if (_home.value < 0.34) root.homeStays = false
            _home.role = "homeBack"
            const to = root.landing
            if (to !== null && (was !== "home" || root.closing !== null)) {
                root._carry("land")
                _x.run(to.x, vx === undefined ? undefined : vx * 0.5); _y.run(to.y, vy === undefined ? undefined : vy * 0.7); _w.run(to.size)
            }
        } else {
            _home.role = root.homeStays ? "appWidth" : "stepAway"
            root._carry("app")
            const card = view === "switcher"
            _x.run(wide / 2, vx); _y.run(tall / 2 - (card ? 12 * Phone.theme.scale : 0), vy === undefined ? undefined : vy * 0.56); _w.run(card ? 0.7 * wide : wide)
        }
        _home.run(view === "home" ? 1 : 0)
        root._settled()
    }
    function _settled() {
        if (!root._going || root.gesturing || _x.running || _y.running || _w.running || _choice.running || _home.running) return
        root._going = false
        if (root._clearing) { root._clearing = false; root.cleared() }
        if (root.view === "home") { root.closing = null; root.index = 0; root.homeStays = true }
        else { root.homeStays = false; if (root.view === "app") root._listGone() }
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

    // The app list an app was opened from stays under it until it is covered.
    function _listGone() {
        if (root.drawer === 0) return
        _drawer.hold(0)
        root.drawerClosed()
    }

    // One card's width of travel, and the strip centred on another card without
    // a jump: the offset it had is given back to the card, which runs out to 0.
    readonly property real pitch: root.cardW + 16 * Phone.theme.scale
    function centreOn(i) {
        const to = Math.max(0, Math.min(root.recents.length - 1, i))
        _x.shift(-(to - root.index) * root.pitch)
        root.index = to
    }
    function dragSlide(v) { _x.hold(Phone.width / 2 + v) }
    function settleSlide(speed) { _x.role = "cardSide"; _x.run(Phone.width / 2, speed) }

    // The cards are drawn while something about them is moving or being chosen,
    // never over an app that is simply in front.
    readonly property bool cards: root.launching === null && root.closing === null && root.recents.length > 0
                                  && (root.view === "switcher" || root.view === "app" && (root.gesturing || root._going)
                                      || root.view === "home" && root._going && (root.landing !== null || root._clearing))

    // Where a card goes on its way home, and comes out of: its icon on the home
    // screen, or without one (`on` false) the middle, a little above the edge.
    property var landing: null      // { top, entry, on, docked, x, y, size }, x and y of its middle
    property var iconOf: null       // HomeView: an entry's icon there, or null
    function _aim(top, entry) {
        const at = entry && root.iconOf ? root.iconOf(entry) : null
        root.landing = { top: top, entry: entry, on: at !== null, docked: at !== null && at.docked,
                         x: at ? at.x : Phone.width / 2, y: at ? at.y : Phone.height - 150 * Phone.theme.scale, size: at ? at.size : root.tile }
    }
    // The app whose icon on home is that card just now: its place there is empty.
    readonly property var flying: root.launching !== null ? root.launching.entry : root.closing !== null ? root.closing.entry
                                  : root.cards && root.landing !== null && root.view !== "switcher" ? root.landing.entry : null

    signal leaving()
    function _leave() { if (root.view === "app" && !root.gesturing && root.launching === null) root.leaving() }
    function goHome(up, side) {
        root._commit()
        root._leave()
        if (root.view !== "home" && root.closing === null) {
            if (root.current) root._aim(root.current, root.entryFor(root.current)); else root.landing = null
        }
        root.closeSheet()
        root.setDrawer(false)
        root.setShade(false)
        OskService.hide()
        root._go("home", up, side)
    }
    function openSwitcher(up, side) {
        root._commit()
        if (root.recents.length === 0) { root.goHome(); return }
        root._leave()
        if (root.view === "home") {
            root.index = 0
            root.closing = null
            const top = root.recents[0]
            root._aim(top, root.entryFor(top))
            root._hold(root.landing.x, root.landing.y, root.landing.size)
        }
        root.setDrawer(false)
        root.setShade(false)
        OskService.hide()
        root._go("switcher", up, side)
    }
    // Every card is thrown away: home comes back at its leisure, and they close
    // once nobody sees them.
    signal cleared()
    property bool _clearing: false
    function clearCards() {
        root._clearing = true
        root.landing = null
        root.closing = null
        root._go("home")
        _home.role = "homeAfter"
    }
    function toggleSwitcher() {
        if (root.view === "switcher" && root.recents[root.index]) root.openApp(root.recents[root.index])
        else root.openSwitcher()
    }
    // from: what was tapped for it, where that is not its icon on home.
    function openApp(top, from) { root._commit(); root._open(top, undefined, undefined, from) }
    // The app `by` cards along: older ones are ahead, newer behind.
    function _beside(by, up, side) {
        const top = root.recents[root.index + by]
        if (!top) { root.stay(up, side); return }
        _order.restart()
        Haptics.play("tick")
        root._open(top, up, side)
    }
    function _open(top, up, side, from) {
        const i = root.recents.indexOf(top)
        if (i < 0) return
        const out = root.view === "home"
        // On its way home still: it turns round where it is.
        const back = out && root._going && root.landing !== null && root.landing.top === top && root.closing === null
        root.closing = null
        if (!out || root.drawer === 0) root.setDrawer(false)
        root.setShade(false)
        root.closeSheet()
        root.centreOn(i)
        if (out && !back) {
            root._aim(top, root.entryFor(top))
            const at = from ? { x: from.x + from.width / 2, y: from.y + from.height / 2, size: from.width } : root.landing
            root._hold(at.x, at.y, at.size)
            root.homeStays = true
        }
        if (top.minimized) top.minimized = false
        top.activate()
        root._go("app", up, side)
    }
    // Back to the app the finger never quite left.
    function stay(up, side) { root._go(root.view, up, side) }

    // ── Starting an app ─────────────────────────────────────────────────────
    // A card with its icon covers the wait, from the tile that was touched to
    // the app's first window. It moves as an open app's does: the pill can take
    // hold of it on its way, and it goes back into its icon.
    property var launching: null    // { entry, listed: from the app list }
    property var closing: null      // the same, given up and on its way back
    property real cover: 1          // its opacity, once the app is behind it
    property string notice: ""
    property bool _drawn: false     // the app's window is there, and has had time to draw
    // Started and not seen yet: tapped again, the same one is waited for.
    property var _due: null         // { entry, until }
    // Given up on by the shell, not by the person: if its window comes after all
    // and nothing else was done since, it opens as it would have.
    property var _late: null        // { entry, until }

    // Rime Apps, where the phone has it, and a way in: "show", kind, id, or
    // "search", words.
    readonly property var store: DesktopEntries.applications.values.find(e => e.id === "org.rimeos.Apps") ?? null
    function openStore(args) {
        if (!root.store || root.launching !== null) return
        const command = root.store.command.concat(args), top = root.runningFor(root.store)
        root.closeSheet()
        if (top) { Quickshell.execDetached(command); root.openApp(top) } else root.launch(root.store, undefined, command)
    }
    // `command` in the place of the entry's own.
    function launch(entry, from, command) {
        if (!entry || root.launching !== null) return
        const top = root.runningFor(entry)
        if (top) { root.openApp(top, from); return }
        const due = root._due !== null && root._due.entry === entry && Date.now() < root._due.until
        OskService.hide()
        root.notice = ""
        root._late = null
        root._grow(entry, from)
        root._cap(entry)
        if (due) return
        LauncherState.recordLaunch(entry.id)
        root._due = { entry: entry, until: Date.now() + _launchCap.interval }
        // The processor's clock up for as long as an app takes to start (rimed).
        Quickshell.execDetached(["rime", "ui", "boost", "1200"])
        if (command) Quickshell.execDetached(command)
        // In this very process: its program would only find that out, in three starts.
        else if (entry.id === "org.rimeos.Settings") root.settingsAsked("")
        else if (!DesktopExec.launch(entry)) root._launchFailed()
    }
    // The first Android app starts Android, which takes 15 s on the 7a by itself.
    function _cap(entry) { _launchCap.interval = entry.id.startsWith("waydroid.") ? 45000 : 15000; _launchCap.restart() }
    // Android starts again after its screen was lost, and the app that was in
    // front, or was just tapped, comes back with it. Whoever starts it asks here
    // first: false once the person has gone on to something else.
    function waitFor(id) {
        const e = DesktopEntries.byId(id)
        if (!e || LockState.locked) return false
        if (root.launching === null) {
            if (root._elsewhere || root.runningFor(e) !== null) return false
            root._late = null
            root.notice = ""
            root._grow(e)
        } else if (root.launching.entry !== e || root._drawn || _reveal.running) return false
        root._cap(e)
        root._due = { entry: e, until: Date.now() + _launchCap.interval }
        return true
    }
    // Out of what was tapped, or its icon on home.
    function _grow(entry, from) {
        _reveal.stop()
        root.cover = 1
        root._drawn = false
        root._going = false
        if (root.closing === null || root.closing.entry !== entry) {
            root._aim(null, entry)
            if (from) root._hold(from.x + from.width / 2, from.y + from.height / 2, from.width)
            else root._hold(root.landing.x, root.landing.y, root.landing.size)
        }
        root.closing = null
        root.launching = { entry: entry, listed: root.drawer > 0 }
        // Out of an app it grows over that one, and home is not seen.
        root.homeStays = root.view === "home"
        root._whole()
    }
    function _whole(up, side) {
        root._carry("app")
        _x.run(Phone.width / 2, side === undefined ? undefined : side * Phone.width)
        _y.run(Phone.height / 2, up === undefined ? undefined : -up * Phone.height * 0.56)
        _w.run(Phone.width)
        _choice.run(0)
        _home.role = "appWidth"
        _home.run(0)
        root._grown()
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
        root._late = { entry: l.entry, until: Date.now() + 60000 }
    }
    function _arrivedLate() {
        const l = root._late
        root._late = null
        root.notice = ""
        if (Date.now() > l.until || root.view !== "home" || root.launching !== null || LockState.locked) return
        root._grow(l.entry)
    }
    // The person has gone on to something else.
    readonly property bool _elsewhere: root.touching || root.gesturing || root.drawer > 0 || root.shade > 0 || root.sheet !== "" || root.view !== "home"
    on_ElsewhereChanged: if (root._elsewhere) { root._late = null; root._asked = null }
    // Given up: tapped again, it is started again.
    function cancelLaunch() { root._due = null; root._putBack(); root.goHome() }
    function _putBack() {
        _launchCap.stop()
        _drawnSoon.stop()
        root._aim(null, root.launching.entry)
        root.closing = root.launching
        root.launching = null
    }
    function _launched(top) {
        _launchCap.stop()
        top.activate()
        root.index = 0
        _drawnSoon.restart()
    }
    readonly property Timer _drawnSoon: Timer { interval: 80; onTriggered: { root._drawn = true; root._grown() } }
    // The card fills the screen, but for a tail nobody sees, and the app is behind it.
    function _grown() {
        if (root.launching !== null && root._drawn && root.full > 0.985 && !root.gesturing && !_reveal.running)
            _reveal.restart()
    }
    readonly property SequentialAnimation _reveal: SequentialAnimation {
        ScriptAction { script: {
            root._drawn = false
            root.view = "app"
            _home.hold(0)
            root.homeStays = false
            root._listGone()
        } }
        NumberAnimation { target: root; property: "cover"; to: 0; duration: Motion.softClear; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.soft }
        ScriptAction { script: root.launching = null }
    }
    // An app that shows nothing: some have no window at all.
    readonly property Timer _launchCap: Timer { interval: 15000; onTriggered: root._launchSlow() }
    readonly property Timer _notice: Timer { interval: 4000; onTriggered: root.notice = "" }

    // ── Shade, drawer, sheets ───────────────────────────────────────────────
    // speed: screens per second, towards open.
    readonly property real shadeReach: Phone.theme.px(Gestures.SHADE_PULL) / Phone.height
    readonly property real drawerReach: Phone.theme.px(Gestures.LIST_PULL) / Phone.height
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
    property real _pushed: 0
    function pushShade(up) {
        root._pushed = Math.max(0, up)
        root.shadeLow = false
        // Never quite shut under a finger: the window would let go of it.
        root.dragShade(Math.max(0.01, Gestures.shadeAt(root._tall * (1 - Math.max(0, up)), root._tall)))
    }
    // Let go at `speed` screens a second, down: it takes as much finger to shut as to open.
    function letShade(speed) {
        root.setShade(Gestures.panelRelease(1 - root._pushed / root.shadeReach, speed / root.shadeReach),
                      speed * root._tall / Gestures.shadeSlope(root.shade, root._tall) * root.shadeReach)
    }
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
    // How far the card was from its place under the finger as that came: it is
    // under it soon, and never jumps there.
    property var _off: ({ x: 0, y: 0, w: 0 })
    function _take(of) {
        root._navOf = of
        root._off = { x: _x.value - Phone.width / 2, y: _y.value - Phone.height / 2, w: _w.value - Phone.width }
        root._hold(_x.value, _y.value, _w.value)
        root._going = false
        root.gesturing = true
    }
    function navBegin() {
        const big = _w.value > 92 * Phone.theme.scale
        if (root.launching !== null && !_reveal.running) { root._take("launch"); return }
        // One that was given up, or is on its way home, is taken back out of the air.
        if (root.closing !== null && root._going && big && root.runningFor(root.closing.entry) === null) {
            root.launching = root.closing
            root.closing = null
            _launchCap.restart()
            root._take("launch")
            return
        }
        if (root.view === "home" && root._going && big && root.landing !== null && root.landing.top && root.recents.indexOf(root.landing.top) >= 0) {
            root.index = root.recents.indexOf(root.landing.top)
            root.view = "app"
            if (!root.homeStays) { _home.role = "stepAway"; _home.run(0) }
            root._take("app")
            return
        }
        if (_reveal.running) { _reveal.stop(); root.launching = null }      // it is there, only not quite clear
        const of = root.sheet !== "" ? "" : root.shade > 0 && !root.shadeLeaving ? "shade" : root.view === "app" ? "app"
                 : root.view === "home" && root.drawer < 1 && !root.drawerOpen ? "drawer" : ""
        if (of === "app") { root._take("app"); return }
        root._navOf = of
        root.gesturing = true
    }
    function navMove(up, side) {
        if (!root.gesturing) return
        if (root._navOf === "shade") { root.pushShade(up); return }
        if (root._navOf === "drawer") { root.dragDrawer(up / root.drawerReach); return }
        if (root._navOf !== "app" && root._navOf !== "launch") return
        const u = Phone.theme.scale, tall = Phone.height, wide = Phone.width
        const at = Gestures.cardUnder(up * tall / u, side * wide / u, root._navOf === "app" && !!root.recents[root.index + (side > 0 ? 1 : -1)])
        const left = Math.exp(-Math.hypot(up * tall, side * wide) / u / 90)
        root._hold(wide / 2 + at.x * u + root._off.x * left, tall / 2 - at.y * u + root._off.y * left, wide * at.size + root._off.w * left)
    }
    // It stopped on its way up. From home that is the switcher, so the drawer it
    // was pulling goes back at once.
    function navPaused() {
        if (root._navOf !== "drawer" || root.recents.length === 0) return
        root._navOf = ""
        root.setDrawer(false)
    }
    function navEnd(verdict, up, side) {
        if (!root.gesturing) return
        if (root._navOf === "launch") {
            root.gesturing = false
            if (root.launching === null) return
            // One whose window is there can be a card among the others, if only with
            // its icon. One that isn't goes home.
            if (verdict === "switcher" && root.runningFor(root.launching.entry) !== null) {
                _drawnSoon.stop()
                root._raise(root.runningFor(root.launching.entry))
                root.index = 0
                root.launching = null
                root.view = "app"
                root.openSwitcher(up, side)
            } else if (verdict === "home" || verdict === "switcher") { root._putBack(); root.goHome(up, side) }
            else root._whole(up, side)
            return
        }
        if (root.sheet !== "")    { root.gesturing = false; if (verdict !== "stay") root.closeSheet(); root._settled(); return }
        // The last of its way out is not it being open: the finger means what is under it.
        if (root.shade > 0 && !root.shadeLeaving) { root.gesturing = false; if (up === undefined || root._navOf !== "shade") root.setShade(verdict === "stay"); else root.letShade(-up); root._settled(); return }
        switch (verdict) {
        case "home":     root.goHome(up, side); break
        case "switcher": root.openSwitcher(up, side); break
        case "drawer":   root.gesturing = false
                         if (root._navOf === "drawer") root.setDrawer(Gestures.panelRelease(root.drawer, up / root.drawerReach), up)
                         else root.setDrawer(!root.drawerOpen)
                         root._settled()     // what came to rest under the finger said so to nobody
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
    // What has the keyboard: a question or a file picker lies over its app and is
    // a window of its own.
    function frontWindow() { return ToplevelManager.activeToplevel ?? root.current }
    function back() {
        if (OskService.open) OskService.hide()
        else if (root.sheet !== "") root.closeSheet()
        else if (root.shade > 0 && !root.shadeLeaving) root.setShade(false)
        else if (root.launching !== null) root.cancelLaunch()
        else if (root.drawer > 0 && !root.drawerLeaving) root.setDrawer(false)
        else if (root.view === "switcher") root.goHome()
        else if (root.view === "app" && root.current) {
            const k = BackKeys.keyFor(root.frontWindow().appId)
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
    property bool padLeft: false    // it was the PIN pad, and not the letters
    readonly property Glide _arrive: Glide { role: "unlock"; epsilon: 0.001 }

    // What a boot test asks for (MobileIpc).
    property bool ready: false
    function status() {
        return JSON.stringify({
            ready: root.ready, view: root.view, moving: root.moving, stage: root.stageUp,
            springs: ["_x", "_y", "_w", "_choice", "_home", "_shade", "_drawer", "_reveal", "_arrive"].filter(k => root[k].running).join(" "),
            shade: Math.round(root.shade * 100) / 100, drawer: Math.round(root.drawer * 100) / 100,
            sheet: root.sheet, apps: root.recents.map(t => t.appId), index: root.index,
            front: root.view === "app" && root.current ? root.current.appId : "",
            launching: root.launching !== null, icon: root.landing !== null && root.landing.on, keyboard: OskService.open, keyboardReady: OskService.ready,
            notifications: NotificationService.count, cards: MobileNotes.keys.length, quiet: MobileNotes.quiet.length,
            screen: IdleDimService.idleState, brightness: BrightnessService.available, film: root.film, turned: PhoneTurn.turned, dnd: ShellState.dnd,
            clock: Time.clock(), locked: LockState.locked, secure: LockState.lockSecure, notice: root.notice
        })
    }
}
