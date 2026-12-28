pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../../"
import "words.js" as Words

// The other half of the app: rime-apps-helper (rime-os, nix/mobile/store),
// which knows the apps there are and installs them. This starts it, hands it
// what a finger asked for, and keeps what it last said.
Singleton {
    id: root

    property bool gone: false
    // catalog: loading, ready, ask (the list costs mobile data) or offline.
    property var state: ({ catalog: "loading", count: 0, installed: {}, updates: [], jobs: [], free: 0, checked: 0, android: { there: "absent" } })
    readonly property var android: root.state.android
    readonly property var updates: Words.updates(root.state)

    property int _tag: 0
    property var _calls: ({})

    // Ask for something. `then(ok, message, event)` hears how it went.
    function ask(what, args, then) {
        const line = Object.assign({ "do": what }, args || {})
        if (then) { line.tag = ++root._tag; root._calls[line.tag] = then }
        if (link.running) link.write(JSON.stringify(line) + "\n")
        else if (then) { delete root._calls[line.tag]; then(false, "The app helper is not running.", null) }
    }
    function act(verb, app, more) { root.ask(verb, Object.assign({ kind: app.kind, id: app.id, name: app.name }, more || {})) }
    // Get it from a list: at once when it is small, `elsewhere` (its page, which
    // says how big it is and what it warns of) when it is not. `heard` either way.
    function get(app, heard, elsewhere) {
        if (app.kind !== "flathub") { heard(); return elsewhere() }
        root.ask("cost", { id: app.id }, (ok, m, e) => {
            heard()
            if (ok && Words.small(e, root.state)) root.act("install", app); else elsewhere()
        })
    }
    function restart() { root.gone = false; link.running = true }

    // The launcher of an app that is on the phone, or null.
    function entry(app) {
        const id = app.kind === "android" ? "waydroid." + app.id : app.with || app.id
        const all = DesktopEntries.applications.values
        return all.find(e => e.id === id) || all.find(e => { const r = Words.removable(e.id, e.command); return r && r.kind === app.kind && r.id === app.id }) || null
    }

    function _hear(line) {
        let e
        try { e = JSON.parse(line) } catch (x) { return }
        switch (e.ev) {
        case "state": root.state = e; break
        case "job": root.state = Object.assign({}, root.state, { jobs: root.state.jobs.map(j => j.id === e.job.id && j.kind === e.job.kind ? e.job : j) }); break
        case "done": { const then = root._calls[e.tag]; delete root._calls[e.tag]; if (then) then(e.ok, e.message, e); break }
        }
    }

    Process {
        id: link
        running: true
        stdinEnabled: true
        command: [Quickshell.env("RIME_APPS_HELPER") || "rime-apps-helper"]
        stdout: SplitParser { onRead: line => root._hear(line) }
        stderr: SplitParser { onRead: line => console.warn("rime-apps-helper: " + line) }
        onRunningChanged: {
            if (running) return
            const calls = root._calls
            root._calls = ({}); root.gone = true
            for (const t in calls) calls[t](false, "The app helper stopped.", null)
        }
    }
}
