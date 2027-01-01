import QtQuick

// A list whose rows stay a moment after their thing has gone, so that they can
// fold away. Give it the live list and how to know a thing again; show one row
// for each number in `ids`, ask row(id) for it, and drop(id) once it has folded.
QtObject {
    id: root
    property var source: []              // the things, in order
    property var same: (a, b) => a === b
    property var ids: []
    property var _rows: ({})
    property int _next: 1
    property int turn: 0                 // moves whenever a row's thing does

    function row(id) { root.turn; return root._rows[id] || { thing: null, gone: true } }
    function drop(id) {
        const r = root._rows[id]
        if (!r || !r.gone) return
        delete root._rows[id]
        root.ids = root.ids.filter(i => i !== id)
    }
    function clear() { root._rows = ({}); root.ids = []; root._sync() }

    onSourceChanged: root._sync()
    Component.onCompleted: root._sync()
    function _sync() {
        const old = root.ids.slice(), used = ({}), now = []
        for (const t of root.source) {
            let id = old.find(i => !used[i] && !root._rows[i].gone && root.same(root._rows[i].thing, t))
            if (id === undefined) id = root._next++
            used[id] = true
            root._rows[id] = { thing: t, gone: false }
            now.push(id)
        }
        // What has gone keeps its place, after the one it stood under.
        old.forEach((id, n) => {
            if (used[id]) return
            root._rows[id] = { thing: root._rows[id].thing, gone: true }
            const above = n > 0 ? now.indexOf(old[n - 1]) : -1
            now.splice(above + 1, 0, id)
        })
        if (now.join() !== old.join()) root.ids = now
        root.turn++
    }
}
