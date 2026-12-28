pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import "../"
import "../services"
import "lists.js" as Lists

// The waiting notifications as the phone shows them: one card an app, and the
// ones nobody has to look at on one line.
Singleton {
    id: root

    function entryFor(n) { return DesktopEntries.byId(n.desktopEntry) ?? DesktopEntries.heuristicLookup(n.appName) }

    function nameFor(n) { const e = root.entryFor(n); return e ? e.name : n.appName || "Notification" }
    // As the clock is set, 12 or 24 hours.
    function timeOf(n) {
        const d = new Date(NotificationService.arrivedAt(n))
        return Time.use24h ? Qt.formatDateTime(d, "HH:mm") : (d.getHours() % 12 || 12) + ":" + Qt.formatDateTime(d, "mm AP")
    }

    readonly property var _sorted: Lists.byApp(NotificationService.list.map(n => {
        const e = root.entryFor(n)
        return { app: e ? e.id : n.appName, name: root.nameFor(n), quiet: n.urgency === NotificationUrgency.Low, asks: root.asks(n) }
    }))
    // Something stands still until it is answered.
    function asks(n) { return n.hints["x-rime-asks"] === true && n.actions.length > 0 }
    // What "Clear all" takes: a question nobody has answered yet is not hidden by it.
    readonly property var clearable: NotificationService.list.filter(n => !root.asks(n))
    function clear() { for (const n of root.clearable.slice()) n.dismiss() }
    // Questions first, then the newest app's; in each, the same.
    readonly property var groups: root._sorted.groups.map(g => ({ key: g.key, name: g.name, notes: g.at.map(i => NotificationService.list[i]) }))
    readonly property var keys: root.groups.map(g => g.key)
    readonly property var quiet: root._sorted.quiet.map(i => NotificationService.list[i])
    function group(key) { return root.groups.find(g => g.key === key) ?? null }
    function waitingFor(entry) { return entry !== null && root.keys.indexOf("app:" + entry.id.toLowerCase()) >= 0 }

    // The newest and its buttons are on every card. The older ones, and all of a
    // long text, for as long as Controls stays open.
    property var _chosen: ({})
    function isOpen(key) { return root._chosen[key] ?? false }
    function toggle(key) { const c = Object.assign({}, root._chosen); c[key] = !root.isOpen(key); root._chosen = c }
    property bool quietOpen: false
    readonly property Connections _shade: Connections {
        target: MobileState
        function onShadeOpenChanged() { if (!MobileState.shadeOpen) { if (root.replyTo) OskService.hide(); root._chosen = ({}); root.quietOpen = false; root.replyTo = null } }
    }
    // Pulled down from its arrival, its card is the open one.
    function show(n) {
        const g = root.groups.find(g => g.notes.indexOf(n) >= 0)
        if (g) { const c = {}; c[g.key] = true; root._chosen = c }
        else root.quietOpen = true
        MobileState.setShade(true)
    }

    // ── A reply, written in the card ────────────────────────────────────────
    property var replyTo: null
    property var _draft: null           // { note, text }: left unsent, it is there again
    function draftFor(n) { return root._draft && root._draft.note === n ? root._draft.text : "" }
    function keep(n, text) { root._draft = text.trim() === "" ? null : { note: n, text: text } }
    function reply(n, text) {
        if (text.trim() === "") return
        root._draft = null; root.replyTo = null
        n.sendInlineReply(text)
    }
    readonly property Connections _notes: Connections {
        target: NotificationService
        function onListChanged() {
            if (root.replyTo && NotificationService.list.indexOf(root.replyTo) < 0) root.replyTo = null
            if (root._draft && NotificationService.list.indexOf(root._draft.note) < 0) root._draft = null
        }
    }

    // What the app meant by a tap on it; without that, the app itself.
    function open(n) {
        const e = root.entryFor(n)
        for (const a of n.actions)
            if (a.identifier === "default") {
                a.invoke()
                MobileState.setShade(false)
                // One that is open cannot raise itself without the compositor's
                // word for it, which few ask for.
                const top = e ? MobileState.runningFor(e) : null
                if (top) MobileState.openApp(top); else MobileState.expect()
                return
            }
        if (!e) return
        MobileState.setShade(false)
        MobileState.launch(e)
        n.dismiss()
    }
    function answer(a) { a.invoke(); MobileState.expect() }
    // As text: a tag is not a way to draw on the phone.
    function plain(body) { return body.replace(/<[^>]*>/g, "").trim() }
}
