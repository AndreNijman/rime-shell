pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// ─────────────────────────────────────────────────────────────
// TaskSource: tasks that are kept somewhere else
//
// The Tasks page (KanbanBoard.qml) keeps its list in tasks.json. Whoever puts a
// program of their own at ~/.config/rime-shell/task-source gets the tasks of
// that program there instead: docs/tasks.md has the contract. Nothing ships
// with one, and without it this looks for the file once and does no more.
//
// It asks while a board is being looked at, and after each change. Changes go
// one at a time, in order; an answer that is older than the last change is
// dropped, so a card never jumps back.
// ─────────────────────────────────────────────────────────────
Singleton {
    id: root

    property string path: Quickshell.env("HOME") + "/.config/rime-shell/task-source"
    property bool checked: false         // whether there is one is known
    property bool active: false          // there is one
    property bool loaded: false          // it has answered

    property var    tasks: []            // as the board has them, `id` a number, `ref` the source's own
    property var    groups: []           // { id, name }
    property var    urgencies: ["low", "medium", "high"]
    property string url: ""              // where all of it can be seen
    property string say: ""              // what the field on a card is for, "" for no field
    property string removeLabel: ""      // what ✕ does, where that is not deleting
    property string message: ""          // from the source, about the list
    property string notice: ""           // about the last change
    property bool   failed: false        // the notice is bad news
    readonly property bool busy: root._queue.length > 0
    property bool   fresh: false         // `tasks` has every change in it
    property var    details: ({})        // ref → the text under an open card

    // The list is in. `forced`: what the board shows was refused, so it must take it.
    signal listed(bool forced)

    property int watchers: 0
    onWatchersChanged: if (root.watchers > 0) { root.active ? root.refresh() : root.check() }

    function check() { if (!look.running) look.running = true }
    function refresh() {
        if (!root.active) return
        if (root.busy || list.running) root._again = true
        else { root._again = false; list.at = root._changes; list.running = true }
    }
    // The board has already drawn it.
    function change(what) {
        root._changes++
        root.fresh = false; root.notice = ""; root.failed = false
        root._queue = root._queue.concat([what])
        root._next()
    }
    function show(ref) {
        root._wanted = ref
        if (!detail.running) { detail.ref = ref; detail.running = true }
    }

    // ── The source's ids are words, the board's are numbers ───────────────────
    property var _ids: ({})
    property int _lastId: 0
    function idOf(ref) {
        const k = "r" + ref
        if (root._ids[k] === undefined) root._ids[k] = ++root._lastId
        return root._ids[k]
    }

    property var    _queue: []
    property int    _changes: 0
    property bool   _again: false
    property bool   _force: false
    property string _wanted: ""

    function _text(v) { return typeof v === "string" ? v : typeof v === "number" ? String(v) : "" }
    function _web(v)  { const s = root._text(v); return /^https?:\/\//.test(s) ? s : "" }
    function _parse(text) {
        try { const o = JSON.parse(text); if (o && typeof o === "object") return o } catch (e) { }
        return { error: "The task source gave no answer" }
    }
    function _task(t) {
        const c = Number(t.column)
        return {
            id: root.idOf(root._text(t.id)), ref: root._text(t.id), title: root._text(t.title), column: c === 1 || c === 2 ? c : 0,
            urgency: root.urgencies.indexOf(t.urgency) >= 0 ? t.urgency : "", dueDate: /^\d{4}-\d\d-\d\d( \d\d:\d\d)?$/.test(t.dueDate) ? t.dueDate : "",
            group: root._text(t.group), tag: root._text(t.tag), note: root._text(t.note), tone: root._text(t.tone),
            locked: root._text(t.locked), url: root._web(t.url), say: root._text(t.say) || root.say
        }
    }
    function _take(o) {
        const list = k => Array.isArray(o[k]) ? o[k] : []
        root.urgencies   = list("urgencies").length ? list("urgencies").map(root._text) : ["low", "medium", "high"]
        root.groups      = list("groups").map(g => ({ id: root._text(g.id), name: root._text(g.name) || root._text(g.id) }))
        root.url         = root._web(o.url)
        root.say         = root._text(o.say)
        root.removeLabel = root._text(o.remove)
        root.message     = root._text(o.message)
        root.tasks       = list("tasks").filter(t => t && root._text(t.id) !== "").map(root._task)
        root.loaded = root.fresh = true
    }
    function _next() {
        if (act.running || root._queue.length === 0) return
        act.body = JSON.stringify(root._queue[0])
        act.stdinEnabled = true
        act.running = true
    }

    Process {
        id: look
        command: ["test", "-f", root.path, "-a", "-x", root.path]
        onExited: code => {
            root.active = code === 0
            if (!root.active) root.loaded = false
            root.checked = true
            if (root.active && root.watchers > 0) root.refresh()
        }
    }

    Process {
        id: list
        property int at: 0
        command: [root.path, "list"]
        stdout: StdioCollector { id: listOut }
        // Not onExited: a program that could not be started has no exit.
        onRunningChanged: {
            if (list.running) return
            late.restart()
            if (list.at !== root._changes) { root._again = true; root._settle(); return }
            const o = root._parse(listOut.text)
            if (o.error) { root.message = root._text(o.error); root.check() }
            else { root._take(o); root.listed(root._force); root._force = false }
            root._settle()
        }
    }

    Process {
        id: act
        property string body: ""
        command: [root.path, "do"]
        onStarted: { act.write(act.body + "\n"); act.stdinEnabled = false }
        stdout: StdioCollector { id: actOut }
        onRunningChanged: {
            if (act.running) return
            const o = root._parse(actOut.text), done = root._queue[0]
            root._queue = root._queue.slice(1)
            root.failed = !!o.error
            root.notice = root._text(o.error) || root._text(o.message)
            if (root.failed) root._force = true
            if (done && done.do === "say") root.show(done.id)
            if (root.notice !== "") quiet.restart()
            root._again = true
            Qt.callLater(root._next)
            root._settle()
        }
    }

    Process {
        id: detail
        property string ref: ""
        command: [root.path, "show", detail.ref]
        stdout: StdioCollector { id: detailOut }
        onRunningChanged: {
            if (detail.running) return
            const o = root._parse(detailOut.text)
            root.details = Object.assign({}, root.details, { [detail.ref]: root._text(o.error) || root._text(o.text) })
            if (root._wanted !== detail.ref) Qt.callLater(root.show, root._wanted)
        }
    }

    function _settle() { Qt.callLater(() => { if (root._again && !root.busy && !list.running) root.refresh() }) }

    Timer { id: quiet; interval: 9000; onTriggered: root.notice = "" }
    // A program that hangs must not hold up what comes after it.
    Timer { interval: 60000; running: act.running;    onTriggered: act.running = false }
    Timer { interval: 60000; running: list.running;   onTriggered: list.running = false }
    Timer { interval: 60000; running: detail.running; onTriggered: detail.running = false }
    Timer { id: late; interval: 15000; repeat: false; onTriggered: if (root.watchers > 0) root.refresh() }
}
