import QtQuick
import Quickshell.Io

// The charge limit, rimed's (org.rimeos.Rimed1.Battery on the system bus), as
// Settings > Power reads and writes it. `refresh()` when it comes on screen;
// nothing polls.
Item {
    id: root
    visible: false
    property bool   supported: false
    property int    from: 0              // charging starts again below this
    property int    to: 100
    property string error: ""
    readonly property bool busy: write.running

    function refresh() { if (!read.running && !write.running) read.running = true }
    function set(end) {
        // rimed refuses a start at or above the end.
        const start = Math.min(root.from, Math.max(0, end - 5))
        root.error = ""
        root.to = end
        write.command = ["busctl", "--system", "call", "org.rimeos.Rimed1", "/org/rimeos/Rimed1",
                         "org.rimeos.Rimed1.Battery", "SetChargeThresholds", "yy", String(start), String(end)]
        write.running = true
    }
    Process {
        id: read
        command: ["busctl", "--system", "get-property", "org.rimeos.Rimed1", "/org/rimeos/Rimed1",
                  "org.rimeos.Rimed1.Battery", "Supported", "ChargeStart", "ChargeEnd"]
        stdout: StdioCollector {
            onStreamFinished: {
                const v = text.trim().split("\n").map(l => l.trim().split(/\s+/)[1] || "")
                root.supported = v[0] === "true"
                if (!root.supported) return
                root.from = parseInt(v[1]) || 0
                root.to = parseInt(v[2]) || 100
            }
        }
    }
    Process {
        id: write
        stderr: StdioCollector { id: said }
        onExited: code => { root.error = code === 0 ? "" : said.text.trim() || "refused"; read.running = true }
    }
}
