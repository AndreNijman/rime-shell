import QtQuick
import Quickshell
import Quickshell.Io

// How the backup to Google stands. bin/rime-photos-backup does all of it, in a process that ends when it is done; it leaves
// what it is at in a file, which is only read while somebody looks.
Item {
    id: root
    property bool shown: false
    property var state: ({})
    readonly property bool linked: root.state.linked === true
    readonly property var settings: root.state.settings || { on: false, mobileData: false, anytime: false, skip: [] }
    property bool connecting: false
    property string said: ""            // the last word of a sign-in or a fetch
    property bool fetching: false
    property string fetched: ""         // the last picture that came from Google
    signal told(string words)
    signal got(string path, int of)

    readonly property string tool: Quickshell.env("RIME_PHOTOS_BACKUP") || "rime-photos-backup"
    readonly property string file: (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/rime-photos/status.json"
    onShownChanged: if (root.shown) root.count()
    function count() { ask.running = false; ask.running = true }
    // A page of Google's, as its own window where Rime has one for it.
    function open(url) { const by = Quickshell.env("RIME_PHOTOS_OPEN"); Quickshell.execDetached(by ? [by, url] : ["xdg-open", url]) }
    function set(name, value) {
        const s = Object.assign({}, root.settings); s[name] = value
        root.state = Object.assign({}, root.state, { settings: s })
        root._run(["set", name, String(value)])
    }
    function skip(folder, on) {
        const s = Object.assign({}, root.settings); s.skip = s.skip.filter(f => f !== folder).concat(on ? [folder] : [])
        root.state = Object.assign({}, root.state, { settings: s })
        root._run(["set", "skip", (on ? "" : "-") + folder])
    }
    // Under systemd where it is, which holds it to little memory and lets everything else go first.
    function now() { Quickshell.execDetached(["sh", "-c", 'systemctl --user start --no-block rime-photos-backup-now.service 2>/dev/null || exec "$0" run --now', root.tool]) }
    function connect() { if (sign.running) return; root.said = ""; root.connecting = true; sign.running = true }
    function stop() { sign.running = false; bring.running = false }
    function disconnect() { root._run(["disconnect"]) }
    function fetch() { if (bring.running) return; root.fetching = true; bring.running = true }

    property var _todo: []
    function _run(args) { root._todo.push(args); root._next() }
    function _next() { if (does.running || root._todo.length === 0) return; does.command = [root.tool].concat(root._todo.shift()); does.running = true }
    Process { id: does; onExited: { if (root._todo.length > 0) root._next(); else root.count() } }

    // It is written several times in a row, and a change during a reading is not told of.
    Timer { id: soon; interval: 150; onTriggered: left.reload() }
    FileView {
        id: left
        path: root.shown ? root.file : ""
        watchChanges: true; printErrors: false
        onFileChanged: soon.restart()
        onLoaded: { try { root.state = Object.assign({}, root.state, JSON.parse(text())) } catch (e) { } }      // half written: the rest is on its way
    }
    Process {
        id: ask
        command: [root.tool, "status"]
        stdout: StdioCollector { onStreamFinished: { try { root.state = JSON.parse(text) } catch (e) { } } }
        // The first time there was no file yet to watch.
        onExited: if (!left.loaded) left.reload()
    }
    Process {
        id: sign
        command: [root.tool, "connect"]
        stdout: SplitParser { onRead: line => { const a = JSON.parse(line); if (a.open) root.open(a.open); if (a.error) root.said = a.error } }
        onExited: { root.connecting = false; root.count() }
    }
    Process {
        id: bring
        command: [root.tool, "pick"]
        stdout: SplitParser { onRead: line => { const a = JSON.parse(line); if (a.open) root.open(a.open); if (a.error) root.told(a.error); if (a.got) root.got(a.got, a.of); if (a.done === 0) root.told("Nothing was picked.") } }
        onExited: root.fetching = false
    }

    // Where each of these files is, once: `then` gets a list.
    function about(paths, then) { one.createObject(root, { paths: paths, then: then }) }
    Component {
        id: one
        Process {
            id: p
            property var paths: []
            property var then: null
            command: [root.tool, "about"].concat(p.paths)
            running: true
            stdout: StdioCollector { id: lines }
            onExited: { const out = []; for (const l of lines.text.split("\n")) { try { out.push(JSON.parse(l)) } catch (e) { } } p.then(out); p.destroy() }
        }
    }
}
