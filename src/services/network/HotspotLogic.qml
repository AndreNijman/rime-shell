import QtQuick
import Quickshell
import Quickshell.Io
import "../../"

// The hotspot's name and password, kept in user_data/hotspot.json. Turning it on
// and off is services/home/QuickToggles.qml, which watches that file.
Item {
    id: root
    visible: false

    // In front of somebody, and done opening: the time to read things again.
    property bool looking: false

    property string ssid:      "RimeShell"
    property string password:  "changeme1"

    property bool   dirty:     false   // unsaved changes

    readonly property string cfgPath:
        Quickshell.env("HOME") + "/.config/rime-shell/src/user_data/hotspot.json"

    // ── Load ──────────────────────────────────────────────────────────────────
    Process {
        id: loadProc
        command: ["bash", "-c",
            "[ -f '" + root.cfgPath + "' ] || " +
            "(mkdir -p \"$(dirname '" + root.cfgPath + "')\" && " +
            "printf '%s' '{\"ssid\":\"RimeShell\",\"password\":\"changeme1\"}' " +
            "> '" + root.cfgPath + "'); " +
            "cat '" + root.cfgPath + "'"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim() === "") return
                try {
                    var o = JSON.parse(text)
                    if (o.ssid)     root.ssid     = o.ssid
                    if (o.password) root.password = o.password
                } catch(e) {}
            }
        }
    }

    // ── Save ──────────────────────────────────────────────────────────────────
    Process {
        id: saveProc; command: []; running: false
        // On stdin: a command line can be read by every program that runs here.
        property string text: ""
        stdinEnabled: true
        onStarted: { write(text); text = ""; stdinEnabled = false }
        onExited: stdinEnabled = true
        onRunningChanged: if (!running) root.dirty = false
    }

    function save() {
        var j = JSON.stringify({ ssid: root.ssid, password: root.password })
        saveProc.command = ["bash", "-c", "cat > \"$1\"", "--", root.cfgPath]
        saveProc.running = false
        saveProc.text = j
        saveProc.running = true
    }

    // The Home tile that starts the hotspot watches this file (QuickSettings'
    // hsCfgFile), so a save here reaches it at once (UI/UX Phase 19: it used to
    // read the file only when the Home page was built).

    // Re-read once the panel is up, not under its open (UI/UX Phase 22).
    onLookingChanged: if (root.looking) loadProc.running = true

    Component.onCompleted: loadProc.running = true
}
