pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "system.js" as Sys

// What the hardware check found, and what the person said of each part. Their
// answers are kept in hardware.json beside the settings.
Singleton {
    id: root
    property var parts: null            // null until read
    property bool failed: false
    property string test: ""            // "" | "touch" | "colour"
    property var verdicts: ({})
    property string _out: ""

    function look() { _ask.ask(["python3", "-I", Quickshell.shellDir + "/src/scripts/rime-hwcheck.py"]) }
    function _read() { root.parts = Sys.parts(root._out, root.verdicts) }
    readonly property Ask _ask: Ask {
        onAnswered: (code, out) => { root._out = out; root._read(); root.failed = code !== 0 || root.parts === null }
    }
    // works: true, false, or null to take it back
    function say(id, works) {
        const v = Object.assign({}, root.verdicts)
        if (works === null) delete v[id]
        else v[id] = { works: works, on: new Date().toISOString().slice(0, 10) }
        root.verdicts = v
        _file.setText(JSON.stringify(v) + "\n")
        root._read()
    }
    readonly property FileView _file: FileView {
        path: Quickshell.env("HOME") + "/.config/rime-shell/src/user_data/hardware.json"
        printErrors: false
        blockLoading: true
        onLoaded: { try { root.verdicts = JSON.parse(text()) ?? {} } catch (e) { console.warn("rime-mobile: hardware.json: " + e) } }
    }
}
