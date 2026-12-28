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
        return { app: e ? e.id : n.appName, name: root.nameFor(n), quiet: n.urgency === NotificationUrgency.Low }
    }))
    // The newest app's first; in each, the newest first.
    readonly property var groups: root._sorted.groups.map(g => ({ key: g.key, name: g.name, notes: g.at.map(i => NotificationService.list[i]) }))
    readonly property var keys: root.groups.map(g => g.key)
    readonly property var quiet: root._sorted.quiet.map(i => NotificationService.list[i])
    function group(key) { return root.groups.find(g => g.key === key) ?? null }
    function waitingFor(entry) { return entry !== null && root.keys.indexOf("app:" + entry.id.toLowerCase()) >= 0 }

    // The card nearest the thumb is open, unless a finger said otherwise since
    // the shade was opened.
    property var _chosen: ({})
    function isOpen(key) { return root._chosen[key] ?? key === root.keys[0] }
    function toggle(key) { const c = Object.assign({}, root._chosen); c[key] = !root.isOpen(key); root._chosen = c }
    property bool quietOpen: false
    readonly property Connections _shade: Connections {
        target: MobileState
        function onShadeOpenChanged() { if (!MobileState.shadeOpen) { root._chosen = ({}); root.quietOpen = false } }
    }

    // What the app meant by a tap on it; without that, the app itself.
    function open(n) {
        for (const a of n.actions)
            if (a.identifier === "default") { a.invoke(); MobileState.setShade(false); return }
        const e = root.entryFor(n)
        if (!e) return
        MobileState.setShade(false)
        MobileState.launch(e)
        n.dismiss()
    }
    // As text: a tag is not a way to draw on the phone.
    function plain(body) { return body.replace(/<[^>]*>/g, "").trim() }
}
