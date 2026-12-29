pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import "earbuds.js" as Buds

// Sony earbuds, through rime-buds (rime-os docs/nixos/earbuds.md), for the phone
// and the desktop. Its `watch` sleeps until something changes, so nothing here
// polls. The other computers are asked where the earbuds are once, when
// something that shows it comes on screen (ServiceRef) and they are not here.
Singleton {
    id: root

    property var state: null
    readonly property bool connected: Buds.connected(root.state)
    readonly property bool known: Buds.known(root.state)
    readonly property string address: root.known ? root.state.device.address : ""
    readonly property string name: root.known ? root.state.device.name || root.state.model || "Earbuds" : ""
    readonly property var device: {     // the same earbuds, as BlueZ has them
        if (root.connected && Bluetooth.defaultAdapter)
            for (const d of Bluetooth.defaultAdapter.devices.values)
                if (d.address === root.state.device.address) return d
        return null
    }
    readonly property string trouble: Buds.trouble(root.state)
    // Why the last change was not made.
    property string problem: ""
    onConnectedChanged: { root.problem = ""; root._across = null; if (!root.connected) { root._wanted = ({}); root._queue = [] } }

    // ── On another computer of yours ─────────────────────────────────────────
    property int refCount: 0
    readonly property bool _asks: root.refCount > 0 && root.known && !root.connected
    on_AsksChanged: if (root._asks && !_where.running) _where.running = true
    property var _across: null
    // "Connected to desk. Left 80%, right 75%", or "".
    readonly property string elsewhere: root.connected ? "" : Buds.elsewhere(root._across)
    readonly property bool moving: _here.running
    // There is something to show: controls, where they are, or how a move went.
    readonly property bool shown: root.connected || root.known && (root.elsewhere !== "" || root.moving || root.problem !== "")

    // Connects them here. Your other computers first pause what plays to them;
    // without any, or without Rime Remote, this is a plain connect.
    function useHere() {
        if (!root.known || root.connected || _here.running) return
        root.problem = ""
        _here.running = true
    }
    readonly property Process _where: Process {
        command: ["sh", "-c", "exec rime remote earbuds where --json 2>/dev/null"]
        stdout: StdioCollector { onStreamFinished: root._across = Buds.across(this.text) }
    }
    readonly property Process _here: Process {
        // Exits 1 with an answer when they would not connect, and without a
        // usable one when Rime Remote could not be asked.
        command: ["sh", "-c", "a=$(rime remote earbuds here --json 2>/dev/null); case $a in *'\"computers\"'*) printf '%s' \"$a\";; *) exec rime-buds connect;; esac"]
        stdout: StdioCollector { id: moved }
        stderr: StdioCollector { id: stayed }
        onExited: code => {
            const a = Buds.across(moved.text)
            if (a) { root._across = a; root.problem = Buds.refused(a) }
            else if (code !== 0) root.problem = Buds.problem(stayed.text)
        }
    }

    // What a control shows: what was asked for until the earbuds have answered.
    property var _wanted: ({})
    function value(setting) {
        const w = root._wanted[setting]
        return w !== undefined ? w : Buds.value(root.state, setting)
    }
    function has(setting) { return Buds.value(root.state, setting) !== null }
    // Asked for and not answered yet.
    function waiting(setting) { return root._sending === setting || root._queue.some(q => q.setting === setting) }

    // One change at a time, and of a setting only the last one asked for.
    property var _queue: []
    property string _sending: ""
    function set(setting, v) {
        root.problem = ""
        root._queue = root._queue.filter(q => q.setting !== setting).concat([{ setting: setting, value: v }])
        root._want(setting, v)
        root._next()
    }
    function retry() {
        if (_retry.running) return
        root.problem = ""
        // One device at a time has the controls: a computer of yours lets go when asked.
        _retry.command = root.state && root.state.disabled ? ["rime-buds", "enable"]
            : root.state && root.state.link === "busy" ? ["sh", "-c", "rime remote earbuds controls --json >/dev/null 2>&1; exec rime-buds refresh"]
            : ["rime-buds", "refresh"]
        _retry.running = true
    }
    function _want(setting, v) { const w = Object.assign({}, root._wanted); if (v === undefined) delete w[setting]; else w[setting] = v; root._wanted = w }
    function _next() {
        if (root._sending !== "" || root._queue.length === 0) return
        const q = root._queue[0]
        root._queue = root._queue.slice(1)
        root._sending = q.setting
        _set.command = Buds.args(q.setting, q.value)
        _set.running = true
    }
    readonly property Process _set: Process {
        stderr: StdioCollector { id: complaint }
        onExited: code => {
            const setting = root._sending
            root._sending = ""
            if (code !== 0) root.problem = Buds.problem(complaint.text)
            // Read back by now: the state is right either way.
            if (!root.waiting(setting)) root._want(setting, undefined)
            root._next()
        }
    }
    readonly property Process _retry: Process {
        stderr: StdioCollector { id: refusal }
        onExited: code => { if (code !== 0) root.problem = Buds.problem(refusal.text) }
    }

    readonly property Process _watch: Process {
        running: true
        // 127: not on this system, and then not asked for again.
        command: ["sh", "-c", "command -v rime-buds >/dev/null 2>&1 || exit 127; exec rime-buds watch"]
        stdout: SplitParser { onRead: line => { const s = Buds.parse(line); if (s) root.state = s } }
        onExited: code => { root.state = null; if (code !== 127) _again.start() }
    }
    readonly property Timer _again: Timer { interval: 60000; onTriggered: root._watch.running = true }
}
