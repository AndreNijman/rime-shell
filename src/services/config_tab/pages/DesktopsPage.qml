import QtQuick
import Quickshell
import Quickshell.Io
import "../../../"
import "../../"
import "../../../components"
import "../../../components/config"
import "../../desktops.js" as D

// Config → Desktops
//
// GNOME, KDE Plasma and COSMIC beside Rime's own sessions (rime-os
// docs/nixos/desktops.md). A desktop is a prebuilt system feature of the
// running release: installing one switches it on and installs the same
// release's variant that carries it. Any number of them can be installed
// beside each other. Whether that variant runs now or from the next restart is
// `rime`'s decision (docs/nixos/desktops.md §3.5): it goes live only when the
// switch restarts nothing a running session uses. On a real machine that is
// the first desktop added (or the last one removed) with no GNOME, KDE Plasma
// or COSMIC session open; with another desktop installed, accounts-daemon runs
// and its unit changes with every desktop added or removed, so the change waits
// for the restart. The row's status and the line under the list are what the
// CLI reported (desktops.js outcome), never a guess.
//
// What the page lists comes from /etc/rime/catalogue.json, the catalogue the
// running system was built with: its `features` whose `group` is "desktop",
// with `in_system` (this system carries it) and `switch` (the file that selects
// it). The disk each choice needs is the published floor of the variant it
// would select (catalogue `floors`): every feature this system carries plus the
// desktop, or minus it to remove it. The arithmetic is in desktops.js
// (tests/desktops-test.js). Nothing is hard-coded except the ids to look for
// when a catalogue predates the `group` field.
//
// Installing and removing need root. The page runs
//     pkexec /usr/bin/rime install <id>      (and `remove`)
// and the desktop's own polkit agent asks for the password (polkit action
// org.rimeos.rime.system, auth_admin_keep). On a system without the catalogue
// (bootc) the page says other desktops are not offered.
CfgScroll {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForHeight(Screen.height) }   // P1-040: this output's sizes

    lifecycle: "live"

    property bool onScreen: false

    readonly property string cataloguePath: Quickshell.env("RIME_CATALOGUE") || "/etc/rime/catalogue.json"

    property var catalogue: null
    property bool catalogueRead: false

    FileView {
        id: catFile
        path: root.cataloguePath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                root.catalogue = JSON.parse(String(text()))
            } catch (e) {
                root.catalogue = null
            }
            root.catalogueRead = true
        }
        onLoadFailed: { root.catalogue = null; root.catalogueRead = true }
    }

    // [{id, title, summary, inSystem, switchPath}]
    readonly property var desktops: D.desktops(root.catalogue)
    function floorText(id) { return D.floorText(root.catalogue, id) }
    function sizeText(id) { return D.sizeText(root.catalogue, id) }

    // ── install / remove ─────────────────────────────────────────────────────
    property string busyId: ""
    property string busyVerb: ""
    property string lastResult: ""
    property bool lastFailed: false
    // id -> {status, line, failed}: what `rime` reported for that desktop this session.
    property var results: ({})

    readonly property Process act: Process {
        command: []
        running: false
        property string _out: ""
        stdout: StdioCollector { onStreamFinished: root.act._out = this.text }
        stderr: StdioCollector { onStreamFinished: if (this.text.trim() !== "") root.act._out += "\n" + this.text }
        onExited: function (code) {
            const r = D.outcome(root.act._out, code)
            const next = Object.assign({}, root.results)
            next[root.busyId] = r
            root.results = next
            root.lastFailed = r.failed
            root.lastResult = r.line
            root.busyId = ""
            root.busyVerb = ""
            catFile.reload()
        }
    }

    function run(verb, id) {
        if (root.busyId !== "")
            return "busy"
        root.busyId = id
        root.busyVerb = verb
        root.lastResult = ""
        root.act._out = ""
        root.act.command = ["pkexec", "/usr/bin/rime", verb, id]
        root.act.running = true
        return verb + " " + id
    }

    Loader {
        width: parent.width
        visible: active
        active: SettingsLook.on
        sourceComponent: Component { DesktopsLook { page: root } }
    }
    Loader {
        width: parent.width
        visible: active
        active: !SettingsLook.on
        sourceComponent: Component {
            Column {
                width: parent ? parent.width : 0
                spacing: root.contentSpacing

                // ── what is on this machine ──────────────────────────────────────────────
                CfgSection {
                    title: "Other desktops"
                    first: true

                    Text {
                        width: parent.width
                        visible: root.catalogueRead && root.desktops.length === 0
                        text: "This system does not offer other desktops."
                        wrapMode: Text.WordWrap
                        font.pixelSize: theme.fs(11)
                        color: Theme.subtext
                    }

                    // Why only the first desktop added, or the last removed, goes live: every desktop enables accounts-daemon,
                    // whose unit names the whole system's packages, so between two systems with a desktop it restarts, and a
                    // restart of it waits for the next boot (rime-os docs/nixos/desktops.md §3.5).
                    Text {
                        width: parent.width
                        visible: root.desktops.length > 0
                        text: "Rime's own sessions stay, and you can install any of these beside each other. Adding or removing a desktop usually takes effect at the next restart. Only adding the first one, or removing the last, can reach the login screen as soon as you log out, and while someone is logged in to GNOME, KDE Plasma or COSMIC every change waits for the restart. Each row says what happened."
                        wrapMode: Text.WordWrap
                        font.pixelSize: theme.typeCaption
                        color: Theme.subtext
                    }

                    Repeater {
                        model: root.desktops
                        delegate: CfgRow {
                            id: row
                            required property var modelData
                            readonly property bool busy: root.busyId === modelData.id
                            label: modelData.title
                            readonly property var result: root.results[modelData.id] || null
                            status: busy ? (root.busyVerb === "install" ? "Installing…" : "Removing…")
                                    : result && result.status !== "" ? result.status
                                    : modelData.inSystem ? "Installed" : ""
                            description: [modelData.summary, root.sizeText(modelData.id),
                                          modelData.inSystem ? "" : root.floorText(modelData.id)]
                                         .filter(s => s !== "").join(". ")

                            CfgButton {
                                label: row.modelData.inSystem ? "Remove" : "Install"
                                icon: row.modelData.inSystem ? "󰆴" : "󰇚"
                                variant: row.modelData.inSystem ? "danger" : "default"
                                enabled: root.busyId === "" && !row.unavailable
                                onClicked: root.run(row.modelData.inSystem ? "remove" : "install", row.modelData.id)
                            }
                        }
                    }

                    Text {
                        width: parent.width
                        visible: root.lastResult !== ""
                        text: root.lastResult
                        wrapMode: Text.WordWrap
                        font.pixelSize: theme.typeCaption
                        color: root.lastFailed ? Theme.danger : Theme.subtext
                    }
                }
            }
        }
    }
}
