pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../"
import "homelayout.js" as Layout

// The home screen's places (homelayout.js), kept in user_data/mobile-home.json,
// which a person may write too.
// Until something on it is used or moved it is worked out from what is installed;
// from then on it is only what was put there, so nothing moves by itself.
Singleton {
    id: root
    readonly property string _path: Quickshell.env("HOME") + "/.config/rime-shell/src/user_data/mobile-home.json"
    property var _kept: null
    readonly property var _mine: {
        const l = root._kept ? Layout.resolve(root._kept, x => MobileApps.idOf(x)) : null
        return l && Layout.bare(l, id => MobileApps.byId(id) !== null, MobileApps.all.length) ? null : l
    }
    readonly property var layout: root._mine ?? Layout.defaults(MobileApps.all.map(e => ({ id: e.id, name: e.name, terminal: e.runInTerminal })))
    readonly property int columns: Layout.COLUMNS
    readonly property int rows: Layout.ROWS

    // What is installed of what is there: { place, entry } or { place, name, apps }.
    // An app that is gone keeps its place in the file, for when it comes back.
    function _seen(place, item) {
        if (!item) return null
        if (item.id) { const e = MobileApps.byId(item.id); return e ? { place: place, entry: e } : null }
        const apps = item.apps.map(id => MobileApps.byId(id)).filter(e => e)
        return apps.length > 0 ? { place: place, name: item.name, apps: apps } : null
    }
    readonly property var dock: root.layout.dock.map((it, i) => root._seen({ dock: i }, it)).filter(x => x)
    readonly property var cells: root.layout.cells.map(x => root._seen({ c: x.c, r: x.r }, x.item)).filter(x => x)
    readonly property var stackAt: Layout.stackAt(root.cells.map(x => x.place))
    function at(place) { return root._seen(place, Layout.get(root.layout, place)) }

    function has(id) { return Layout.has(root.layout, id) }
    function add(id)          { root._keep(Layout.add(root.layout, id)) }
    function remove(id)       { root._keep(Layout.remove(root.layout, id)) }
    function move(from, to)   { root._keep(Layout.move(root.layout, from, to)) }
    function rename(at, name) { root._keep(Layout.rename(root.layout, at, name)) }
    function settle()         { if (!root._mine) root._keep(root.layout) }

    property bool _loaded: false
    function _keep(l) {
        root._kept = l
        if (root._loaded) _file.setText(JSON.stringify(Layout.toFile(l), null, 2) + "\n")
    }
    FileView {
        id: _file
        path: root._path
        printErrors: false
        atomicWrites: true
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            let o = null
            try { o = Layout.fromFile(JSON.parse(text())) } catch (e) { console.warn("rime-mobile: mobile-home.json: " + e) }
            if (o) root._kept = o
            root._loaded = true
        }
        onLoadFailed: root._loaded = true
        onSaveFailed: error => console.warn("rime-mobile: the home screen was not saved: " + FileViewError.toString(error))
    }
}
