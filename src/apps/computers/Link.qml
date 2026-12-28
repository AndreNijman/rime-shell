pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../../"

// The other half of the app: rime-computers-link (rime-os, rimed/rime-computers),
// which holds this phone's keys and speaks to the computers. This starts it,
// hands it what a finger asked for, and keeps what it last said.
//
// Every rule about what may be answered is over there. A screen that asks for
// something wrong gets a refusal, in words.
Singleton {
    id: root

    // "starting", "none" (no passcode chosen yet), "locked", "open" or "gone".
    property string vault: "starting"
    property var computers: []
    property bool pairing: false
    property bool joining: false    // this phone, as one of the Rime computers
    property var sessions: ({})     // by computer: a list, or null before the first
    property var asks: ({})         // by computer: approvals, requests, grants, system
    property var start: ({})        // by computer: projects, agents
    property var tail: null
    property var pad: null
    readonly property var waiting: _waiting
    // What was sent to each session from here since the app opened, and whether
    // it has written anything after that. Forgotten with the keys.
    property var sent: ({})

    signal term(var frame)
    signal copied(string text)
    signal locked()

    property var _waiting: []
    property int _tag: 0
    property var _calls: ({})

    function computer(id) { return root.computers.find(c => c.id === id) || null }
    function session(id, n, started) {
        return (root.sessions[id] || []).find(s => s.id === n && s.started === started) || null
    }

    // Ask for something. `then(ok, message, event)` hears how it went.
    function ask(what, args, then) {
        const line = Object.assign({ "do": what }, args || {})
        if (then) {
            line.tag = ++root._tag
            root._calls[line.tag] = then
        }
        if (link.running) link.write(JSON.stringify(line) + "\n")
        else if (then) { delete root._calls[line.tag]; then(false, "The connection helper is not running.", null) }
    }

    function key(id, n, started) { return id + " " + n + " " + started }
    function wrote(k, text) { root.sent = root._with(root.sent, k, (root.sent[k] || []).slice(-19).concat({ text: text, answered: false })) }
    function _tail(e) {
        const was = root.tail
        root.tail = e
        if (!was || was.computer !== e.computer || was.id !== e.id || was.lines.join("\n") === e.lines.join("\n")) return
        const m = {}
        for (const k in root.sent) m[k] = k.startsWith(e.computer + " " + e.id + " ") ? root.sent[k].map(s => ({ text: s.text, answered: true })) : root.sent[k]
        root.sent = m
    }

    function restart() { root.vault = "starting"; link.running = true }

    function _with(map, id, v) { const m = Object.assign({}, map); m[id] = v; return m }

    function _hear(line) {
        let e
        try { e = JSON.parse(line) } catch (x) { return }
        switch (e.ev) {
        case "state":
            root.vault = e.vault; root.computers = e.computers; root.pairing = e.pairing; root.joining = e.joining === true
            break
        case "sessions": root.sessions = root._with(root.sessions, e.computer, e.list); break
        case "asks": root.asks = root._with(root.asks, e.computer, e); break
        case "start": root.start = root._with(root.start, e.computer, e); break
        case "tail": root._tail(e); break
        case "pad": root.pad = e; break
        case "term": root.term(e); break
        case "copy": root.copied(e.text); break
        case "locked":
            root.sessions = ({}); root.asks = ({}); root.start = ({}); root.tail = null; root.pad = null; root.computers = []; root.sent = ({})
            root.locked()
            break
        case "done": {
            const then = root._calls[e.tag]
            delete root._calls[e.tag]
            if (then) then(e.ok, e.message, e)
            break
        }
        }
    }

    Process {
        id: link
        running: true
        stdinEnabled: true
        command: [Quickshell.env("RIME_COMPUTERS_LINK") || "rime-computers-link"]
        stdout: SplitParser { onRead: line => root._hear(line) }
        stderr: SplitParser { onRead: line => console.warn("rime-computers-link: " + line) }
        onRunningChanged: if (!running) root._ended()
    }
    function _ended() {
        const calls = root._calls
        root._calls = ({})
        root._hear('{"ev":"locked"}')
        root.vault = "gone"
        for (const t in calls) calls[t](false, "The connection helper stopped.", null)
    }
}
