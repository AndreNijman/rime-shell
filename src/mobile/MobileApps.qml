pragma Singleton
import QtQuick
import Quickshell
import "../services"
import "../services/search.js" as Search
import "lists.js" as Lists

// The installed apps as the phone lists them: by name, and by what was typed.
Singleton {
    id: root

    readonly property var all: {
        const out = DesktopEntries.applications.values.filter(Lists.onPhone)
        return out.sort((a, b) => a.name.localeCompare(b.name))
    }
    function find(term) {
        const t = term.trim().toLowerCase()
        if (t === "") return root.all
        // As typed, at the start of a word or inside one; letters here and there
        // only where that finds nothing.
        const near = root.all.filter(e => Lists.holds([e.name, e.genericName, e.comment].concat(e.keywords ?? []), t))
        return (near.length > 0 ? near : root.all).map(e => ({ e: e, s: Search.scoreFields(e.name, [e.genericName, e.comment].concat(e.keywords ?? []).join(" "), t) }))
                       .filter(x => x.s > 0)
                       .sort((a, b) => b.s - a.s || LauncherState.score(b.e.id) - LauncherState.score(a.e.id))
                       .map(x => x.e)
    }
    readonly property var _byId: new Map(root.all.map(e => [e.id, e]))
    readonly property var _byName: new Map(root.all.map(e => [e.name.toLowerCase(), e.id]))
    function byId(id) { return root._byId.get(id) ?? null }
    function idOf(text) { return root._byId.has(text) ? text : root._byName.get(text.toLowerCase()) ?? null }

    // Where each letter starts, for the strip beside the list.
    readonly property var letters: Lists.letters(root.all.map(e => e.name))

    // The four most used, for the row by the thumb. Worked out as the drawer
    // closes, never while it is looked at.
    property var likely: []
    function _guess() { root.likely = LauncherState.topRecent(12).map(id => root.byId(id)).filter(e => e).slice(0, 4)
                       // Not four yet: the dock's make up the row.
                       for (const d of HomeLayout.dock)
                           if (root.likely.length < 4 && d.entry && root.likely.indexOf(d.entry) < 0) root.likely = root.likely.concat([d.entry]) }
    readonly property Connections _drawer: Connections { target: MobileState; function onDrawerClosed() { root._guess() } }
    readonly property Connections _history: Connections { target: LauncherState; function onHistoryChanged() { if (MobileState.drawer === 0) root._guess() } }
    onAllChanged: if (MobileState.drawer === 0) root._guess()
}
