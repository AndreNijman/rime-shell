pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Tracks live system installs (`rime install`/`remove`/`update`, desktop installs)
// and active browser downloads (`*.crdownload`, `*.part`, `*.download`, `*.opdownload`)
// so the notch stays dynamic across every app and terminal without plugins.
Singleton {
    id: root

    property bool   installing: false
    property string installVerb: ""
    property string installTarget: ""
    property string installLabel: ""

    property int    downloadCount: 0
    property string downloadName: ""
    property string downloadLabel: ""
    readonly property bool downloading: root.downloadCount > 0

    readonly property string _downloadsDir: (Quickshell.env("XDG_DOWNLOAD_DIR") || (Quickshell.env("HOME") + "/Downloads"))

    function openDownloads() {
        Quickshell.execDetached(["xdg-open", root._downloadsDir])
    }

    function _formatTarget(raw) {
        const s = (raw || "").trim()
        if (!s) return ""
        const known = { gnome: "GNOME", kde: "KDE Plasma", plasma: "KDE Plasma", cosmic: "COSMIC", steam: "Steam", gamescope: "Gamescope" }
        return known[s.toLowerCase()] || s
    }

    function _parse(text) {
        const lines = (text || "").split("\n")
        let instLine = "", dlFiles = []
        for (const l of lines) {
            if (l.startsWith("INST:")) instLine = l.slice(5).trim()
            else if (l.startsWith("DL:")) {
                const f = l.slice(3).trim()
                if (f) dlFiles.push(f)
            }
        }
        // Parse active `rime install/remove/update <target>`
        const m = instLine.match(/(?:^|\/|\s)rime\s+(install|remove|update)(?:\s+([A-Za-z0-9_.+-]+))?/)
        if (m) {
            const verb = m[1]
            const target = root._formatTarget(m[2] || "")
            root.installing = true
            root.installVerb = verb
            root.installTarget = target
            const word = verb === "install" ? "Installing" : verb === "remove" ? "Removing" : "Updating"
            root.installLabel = target ? (word + " " + target) : word
        } else {
            root.installing = false
            root.installVerb = ""
            root.installTarget = ""
            root.installLabel = ""
        }
        // Parse active browser downloads
        root.downloadCount = dlFiles.length
        if (dlFiles.length > 0) {
            const base = dlFiles[0].replace(/^.*\//, "").replace(/\.(crdownload|part|download|opdownload)$/i, "")
            root.downloadName = base || "Download"
            root.downloadLabel = dlFiles.length === 1 ? root.downloadName : (dlFiles.length + " downloads")
        } else {
            root.downloadName = ""
            root.downloadLabel = ""
        }
    }

    Process {
        id: probe
        command: ["sh", "-c",
            "d=\"${XDG_DOWNLOAD_DIR:-$HOME/Downloads}\"; " +
            "line=$(pgrep -af '(^|/| )rime (install|remove|update)( |$)' 2>/dev/null | grep -v -e 'pgrep' -e ' --check' -e ' --plan' | head -n 1); " +
            "[ -n \"$line\" ] && printf 'INST:%s\\n' \"$line\"; " +
            "[ -d \"$d\" ] && find \"$d\" -maxdepth 1 -type f \\( -name '*.crdownload' -o -name '*.part' -o -name '*.download' -o -name '*.opdownload' \\) 2>/dev/null | head -n 5 | sed 's/^/DL:/'"
        ]
        stdout: StdioCollector { onStreamFinished: root._parse(this.text) }
    }

    Timer {
        interval: 4000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: if (!probe.running) probe.running = true
    }
}
