pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Wayland
import "../"
import "../services"

// ─────────────────────────────────────────────────────────────────────────────
// MobileState — what is in front, and every move between home, an app, the
// switcher and the shade.
//
//   view   "home" | "app" | "switcher": where the phone is, or is going
//   lift   0 the app fills the screen, 1 it is a card in the switcher
//   home   0 .. 1, how much of the home screen is there
//   shade, drawer   0 closed, 1 open
//
// A finger writes lift, shade and drawer directly; letting go picks a target
// (gestures.js) and one animation takes them there. Everything is drawn by one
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
    property real lift: 1
    property real home: 1
    property real slide: 0          // the cards' sideways offset under a finger, px
    property real shade: 0
    property real drawer: 0
    property bool gesturing: false
    property string sheet: ""       // "" | "wifi" | "bluetooth" | "power" | "app"
    property var sheetApp: null     // the desktop entry the "app" sheet is about

    readonly property bool moving: _settle.running || _reveal.running
    readonly property bool stageUp: root.view !== "app" || root.gesturing || root.moving
                                    || root.shade > 0 || root.sheet !== "" || root.launching !== null

    // ── Open apps, the one last used first ──────────────────────────────────
    property var recents: []
    readonly property var current: root.recents.length > 0 ? root.recents[0] : null
    // Which card the switcher is centred on.
    property int index: 0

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
        // An app that opens itself while the person is elsewhere waits in the
        // switcher instead of taking the screen.
        const taking = root.launching !== null || root.view === "app"
        root.recents = taking || root.recents.length === 0
            ? [top].concat(root.recents)
            : [root.recents[0], top].concat(root.recents.slice(1))
        if (root.launching !== null) root._launched(top)
        else if (root.view === "app") top.activate()
    }
    function _closed(top) {
        const front = root.view === "app" && root.recents[0] === top
        root.recents = root.recents.filter(t => t !== top)
        root._dropShot(top)
        if (root.index > 0 && root.index >= root.recents.length) {
            root.centreOn(root.recents.length - 1)
            if (root.view === "switcher") root.settleSlide()
        }
        if (front && root.launching === null) root.goHome()
        else if (root.view === "switcher" && root.recents.length === 0) root.goHome()
    }
    readonly property Connections _active: Connections {
        target: ToplevelManager
        function onActiveToplevelChanged() {
            // An app raised another one (a link opened in the browser).
            const t = ToplevelManager.activeToplevel
            if (t && root.view === "app" && !root.moving && !root.gesturing && root.recents.indexOf(t) > 0)
                root._raise(t)
        }
    }

    // ── Moves ───────────────────────────────────────────────────────────────
    function _go(view) {
        root._land()
        root.view = view
        root.gesturing = false
        _toSlide.stop()
        _settle.stop()
        _toLift.to = view === "app" ? 0 : 1
        _toHome.to = view === "home" ? 1 : 0
        _settle.start()
    }
    readonly property ParallelAnimation _settle: ParallelAnimation {
        NumberAnimation { id: _toLift; target: root; property: "lift"
            duration: Motion.morphEnter; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel }
        NumberAnimation { id: _toHome; target: root; property: "home"
            duration: Motion.morphEnter; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel }
        NumberAnimation { target: root; property: "slide"; to: 0
            duration: Motion.morphEnter; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel }
        onFinished: root._land()
    }
    // The card that grew is the app in front now.
    function _land() {
        if (root.view !== "app") return
        const top = root.recents[root.index]
        if (top) root._raise(top)
        root.index = 0
    }

    // One card's width of travel, and the strip centred on another card without
    // a jump: the offset it had is given back to `slide`, which runs out to 0.
    readonly property real pitch: Phone.width * (1 - 0.3 * Math.min(1, root.lift)) + Phone.theme.px(16)
    function centreOn(i) {
        const to = Math.max(0, Math.min(root.recents.length - 1, i))
        root.slide -= (to - root.index) * root.pitch
        root.index = to
    }
    function settleSlide() { _toSlide.restart() }
    readonly property NumberAnimation _toSlide: NumberAnimation {
        target: root; property: "slide"; to: 0; duration: Motion.selection
        easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel
    }

    // The cards are drawn while something about them is moving or being chosen,
    // never over an app that is simply in front.
    readonly property bool cards: root.launching === null && root.recents.length > 0
                                  && (root.view !== "app" || root.gesturing || _settle.running)

    function goHome() {
        root.closeSheet()
        root.setDrawer(false)
        root.setShade(false)
        OskService.hide()
        root._go("home")
    }
    function openSwitcher() {
        if (root.recents.length === 0) { root.goHome(); return }
        root.setDrawer(false)
        root.setShade(false)
        OskService.hide()
        root._go("switcher")
    }
    function openApp(top) {
        const i = root.recents.indexOf(top)
        if (i < 0) return
        root.setDrawer(false)
        root.setShade(false)
        root.closeSheet()
        root._land()
        root.centreOn(root.recents.indexOf(top))
        if (top.minimized) top.minimized = false
        top.activate()
        root._go("app")
    }
    // Back to the app the finger never quite left.
    function stay() { root._go(root.view) }

    // ── Starting an app ─────────────────────────────────────────────────────
    // A card with its icon covers the wait, from the tile that was touched to
    // the app's first window.
    property var launching: null    // { entry, from: rect }
    property real grow: 0           // the card, 0 at the tile, 1 full screen
    property real cover: 1          // its opacity, once the app is behind it
    property string notice: ""

    function launch(entry, from) {
        if (!entry || root.launching !== null) return
        const top = root.runningFor(entry)
        if (top) { root.openApp(top); return }
        LauncherState.recordLaunch(entry.id)
        OskService.hide()
        root.notice = ""
        root.cover = 1
        root.grow = 0
        root.launching = { entry: entry, from: from ?? Qt.rect(Phone.width / 2, Phone.height / 2, 0, 0) }
        _grow.restart()
        _launchCap.restart()
        if (!DesktopExec.launch(entry)) root._launchFailed()
    }
    function _launchFailed() {
        if (root.launching === null) return
        root.notice = root.launching.entry.name + " did not open"
        _launchCap.stop()
        root.launching = null
        _notice.restart()
        root.goHome()
    }
    function cancelLaunch() {
        _launchCap.stop()
        root.launching = null
        root.goHome()
    }
    function _launched(top) {
        _launchCap.stop()
        top.activate()
        root.index = 0
        _reveal.restart()
    }
    readonly property NumberAnimation _grow: NumberAnimation {
        target: root; property: "grow"; to: 1; duration: Motion.morphEnter
        easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel
    }
    readonly property SequentialAnimation _reveal: SequentialAnimation {
        // The card finishes growing, and the app gets time to draw.
        PauseAnimation { duration: Math.max(Motion.morphEnter, Motion.settle) }
        ScriptAction { script: {
            root.view = "app"
            root.lift = 0
            root.home = 0
            root.drawer = 0
        } }
        NumberAnimation { target: root; property: "cover"; to: 0; duration: Motion.fadeOut }
        ScriptAction { script: root.launching = null }
    }
    // An app that shows nothing: some have no window at all.
    readonly property Timer _launchCap: Timer { interval: 15000; onTriggered: root._launchFailed() }
    readonly property Timer _notice: Timer { interval: 4000; onTriggered: root.notice = "" }

    // ── Shade, drawer, sheets ───────────────────────────────────────────────
    function setShade(open)  { _toShade.stop();  _toShade.to  = open ? 1 : 0; _toShade.start()
                               Popups.notificationsOpen = open
                               if (open) OskService.hide() }
    function setDrawer(open) { _toDrawer.stop(); _toDrawer.to = open ? 1 : 0; _toDrawer.start()
                               if (!open) root.drawerClosed() }
    function dragShade(v)  { _toShade.stop();  root.shade  = Math.max(0, Math.min(1, v)) }
    function dragDrawer(v) { _toDrawer.stop(); root.drawer = Math.max(0, Math.min(1, v)) }
    readonly property bool shadeOpen:  _toShade.running  ? _toShade.to  === 1 : root.shade  === 1
    readonly property bool drawerOpen: _toDrawer.running ? _toDrawer.to === 1 : root.drawer === 1
    // On its way out, a panel takes no more touches: the next tap is meant for
    // what is under it.
    readonly property bool shadeLeaving:  _toShade.running  && _toShade.to  === 0
    readonly property bool drawerLeaving: _toDrawer.running && _toDrawer.to === 0
    signal drawerClosed()
    signal searchAsked()
    readonly property NumberAnimation _toShade: NumberAnimation {
        target: root; property: "shade"; duration: Motion.morphEnter
        easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel }
    readonly property NumberAnimation _toDrawer: NumberAnimation {
        target: root; property: "drawer"; duration: Motion.morphEnter
        easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel }

    function openSheet(name, app) { root.sheetApp = app ?? null; root.sheet = name }
    function closeSheet() { root.sheet = "" }

    // ── The navigation pill's finger ────────────────────────────────────────
    function navBegin() {
        if (root.launching !== null) return
        root._land()
        _settle.stop()
        root.gesturing = true
    }
    function navMove(up, side) {
        if (!root.gesturing || root.view !== "app") return
        root.lift = Math.max(0, Math.min(1.15, up / 0.3))
        // Nothing lies to the right of the newest app: that way only gives a little.
        root.slide = (side > 0 && root.recents.length > 1 ? side : side * 0.2) * Phone.width
    }
    function navEnd(verdict) {
        if (!root.gesturing) return
        if (root.sheet !== "")    { root.gesturing = false; if (verdict !== "stay") root.closeSheet(); return }
        if (root.shade > 0)       { root.gesturing = false; if (verdict !== "stay") root.setShade(false); return }
        switch (verdict) {
        case "home":     root.goHome(); break
        case "switcher": root.openSwitcher(); break
        case "drawer":   root.gesturing = false
                         if (root.drawerOpen) root.setDrawer(false); else root.setDrawer(true)
                         break
        case "previous": root.openApp(root.recents[1]); break
        default:         root.stay()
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
    }

    // What a boot test asks for (MobileIpc).
    property bool ready: false
    function status() {
        return JSON.stringify({
            ready: root.ready, view: root.view, moving: root.moving, stage: root.stageUp,
            shade: Math.round(root.shade * 100) / 100, drawer: Math.round(root.drawer * 100) / 100,
            sheet: root.sheet, apps: root.recents.map(t => t.appId), index: root.index,
            launching: root.launching !== null, keyboard: OskService.open, keyboardReady: OskService.ready,
            notifications: NotificationService.count, dnd: ShellState.dnd,
            locked: LockState.locked, secure: LockState.lockSecure, notice: root.notice
        })
    }
}
