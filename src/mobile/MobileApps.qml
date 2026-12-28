pragma Singleton
import QtQuick
import Quickshell
import "../services"
import "../services/search.js" as Search
import "lists.js" as Lists
import "homelayout.js" as Layout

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
    function idOf(text) { return root._byId.has(text) ? text : root._byName.get(text.toLowerCase()) ?? Layout.known(text, Array.from(root._byId.keys())) }

    // Where each letter starts, for the strip beside the list.
    readonly property var letters: Lists.letters(root.all.map(e => e.name))

    // The four most used, for the row over the list. Worked out once the drawer is
    // out of sight, and laid out again only if they are others: four new tiles as
    // the finger lets go would hold up the drawer's first frames on the way down.
    // As the shell starts, the apps come in one at a time and count once.
    property var likely: []
    function _guess() {
        if (MobileState.drawer === 0)
            root.likely = Lists.likely(LauncherState.topRecent(12).map(id => root.byId(id)), HomeLayout.dock.map(d => d.entry), root.likely)
    }
    readonly property Connections _drawer: Connections { target: MobileState; function onDrawerChanged() { if (MobileState.drawer === 0) Qt.callLater(root._guess) } }
    readonly property Connections _history: Connections { target: LauncherState; function onHistoryChanged() { Qt.callLater(root._guess) } }
    readonly property Connections _dock: Connections { target: HomeLayout; function onDockChanged() { Qt.callLater(root._guess) } }
    onAllChanged: Qt.callLater(root._guess)
}
