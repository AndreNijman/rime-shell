pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../"
import "earbuds.js" as Buds

// Sony earbuds, through rime-buds (rime-os nix/mobile/earbuds). Its `watch`
// sleeps until something changes, so nothing here polls.
Singleton {
    id: root

    property var state: null
    readonly property bool connected: Buds.connected(root.state)
    readonly property string name: root.connected ? root.state.device.name || root.state.model || "Earbuds" : ""
    readonly property var device: {     // the same earbuds, as BlueZ has them
        if (root.connected && Radios.bluetooth)
            for (const d of Radios.bluetooth.devices.values)
                if (d.address === root.state.device.address) return d
        return null
    }
    readonly property string brief: Buds.brief(root.state)
    readonly property string trouble: Buds.trouble(root.state)
    // Why the last change was not made.
    property string problem: ""
    onConnectedChanged: { root.problem = ""; if (!root.connected) { root._wanted = ({}); root._queue = [] } }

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
        _retry.command = ["rime-buds", root.state && root.state.disabled ? "enable" : "refresh"]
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
