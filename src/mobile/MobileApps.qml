pragma Singleton
import QtQuick
import Quickshell
import "../services"
import "../services/search.js" as Search

// The installed apps as the phone lists them: by name, and by what was typed.
Singleton {
    id: root

    readonly property var all: {
        const out = DesktopEntries.applications.values.filter(e => !e.noDisplay && e.name)
        return out.sort((a, b) => a.name.localeCompare(b.name))
    }
    function find(term) {
        const t = term.trim().toLowerCase()
        if (t === "") return root.all
        return root.all.map(e => ({ e: e, s: Search.scoreFields(e.name, [e.genericName, e.comment].concat(e.keywords ?? []).join(" "), t) }))
                       .filter(x => x.s > 0)
                       .sort((a, b) => b.s - a.s || LauncherState.score(b.e.id) - LauncherState.score(a.e.id))
                       .map(x => x.e)
    }
    // The home screen: what was put there. Until anything is, the first of the
    // list, in an order that stays put: an icon that moves after it is used is
    // one a thumb misses the next time.
    readonly property var home: {
        const pinned = LauncherState.pinned.map(id => root.all.find(e => e.id === id)).filter(e => e)
        return pinned.length > 0 ? pinned.slice(0, 20) : root.all.slice(0, 8)
    }
}
