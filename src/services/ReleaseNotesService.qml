pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../"
import "../nexus"
import "releasenotes.js" as R

// ─── ReleaseNotesService ────────────────────────────────────────────────────
// The "What's in this update" window: what it shows, and having that here
// before anybody asks, so it opens at once and with no network.
//
// Where the notes come from, in order:
//   1. The update. rime-os puts the notes in the signed release document, and
//      the update check writes them to /var/lib/rime/release-notes.json
//      (RIME_RELEASE_NOTES) as it finds the update, before it is downloaded.
//   2. ~/.cache/rime-shell/release-notes.json: what was fetched from
//      rimeos.com. Fetched in the background as soon as an update is known
//      that (1) says nothing about (a bootc image, an older release), and
//      tried again, further and further apart, until it is there.
// Nothing is fetched while the notes are here, and nothing is sent: two plain
// GETs of public files.
//
// The window is windows/ReleaseNotes.qml in the shell, settings.qml's own in a
// session without it. The phone shows a page of its Settings instead.
// ────────────────────────────────────────────────────────────────────────────
Singleton {
    id: root

    readonly property string osPath: Quickshell.env("RIME_RELEASE_NOTES") || "/var/lib/rime/release-notes.json"
    readonly property string cachePath: (Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache") + "/rime-shell/release-notes.json"
    readonly property string site: "https://rimeos.com/updates"
    // Off in the test harness, whose shells must not reach the network.
    readonly property bool mayFetch: Quickshell.env("RIME_RELEASE_NOTES_FETCH") !== "0"

    property var _os: ({})
    property var _cache: ({})
    readonly property var notes: R.merge(root._cache, root._os)
    function has(id) { return R.has(root.notes, id) }

    FileView {
        path: root.osPath
        watchChanges: true
        printErrors: false
        onFileChanged: this.reload()
        onLoaded: root._os = R.parse(this.text())
        onLoadFailed: root._os = ({})
    }
    FileView {
        id: cacheFile
        path: root.cachePath
        printErrors: false
        atomicWrites: true
        // Fetched ones that came in first stay.
        onLoaded: root._cache = R.merge(R.parse(this.text()), root._cache)
    }

    // ── The window ──────────────────────────────────────────────────────────
    property bool open: false
    property string screenName: ""
    // It opened by itself, after an update: it takes no keys until it is used.
    property bool quiet: false
    property string id: ""             // "": recent releases
    property string from: ""
    property bool _fromSettings: false
    // Built on the first opening and kept (shell.qml).
    property bool built: false

    readonly property bool ready: R.has(root.notes, root.id)
    function page() { return R.rows(root.notes, root.id, root.from) }
    readonly property var rows: root.open ? root.page() : []
    readonly property string url: root.site + (root.id !== "" ? "/" + root.id + (root.from !== "" ? "?from=" + root.from : "") : "")

    // `url`: an update page's address, as liveupdate.js whatsNew() makes them.
    // Anything else is refused.
    function show(url, screen, quiet) {
        if (!root.look(url)) return false
        // Settings is a layer above ordinary windows that holds the keyboard:
        // it makes room, and is back when this closes.
        if (!root.open) root._fromSettings = NexusState.open && !quiet
        if (root._fromSettings) NexusState.close()
        root.screenName = screen || (root._fromSettings ? NexusState.effectiveScreen : CompositorService.focusedOutput)
        root.quiet = quiet === true
        root.built = true
        root.open = true
        return true
    }
    // Only which notes are meant, for a page that is its own window (the phone).
    function look(url) {
        const at = R.parseUrl(url)
        if (!at) { console.warn("ReleaseNotesService: not an update page: " + String(url).slice(0, 120)); return false }
        root.id = at.id
        root.from = at.from
        if (!root.ready) root.want(at.id, at.from)
        return true
    }
    function close() {
        if (!root.open) return
        root.open = false
        const back = root._fromSettings
        root._fromSettings = false
        if (back && !NexusState.open) NexusState.openAt("updates", root.screenName)
    }
    // Settings asked for in the meantime: it is not brought back a second time.
    Connections {
        target: NexusState
        function onOpenChanged() { if (NexusState.open) root._fromSettings = false }
    }

    // ── Having them before they are asked for ───────────────────────────────
    readonly property var _update: UpdateStateService.whatsNew
    on_UpdateChanged: if (root._update && root._update.release !== "") root.want(root._update.release, root._update.from)

    property var _wanted: null          // { id, from } not held yet
    property int _tries: 0
    readonly property bool fetching: indexProc.running || notesProc.running
    // The wait before the next try: 1, 2, 4 … 64 minutes. Somebody is looking: 10 s.
    readonly property int _wait: root.open && !root.ready ? 10000 : 60000 * Math.pow(2, Math.min(root._tries, 6))

    function want(id, from) {
        if (root.has(id)) return
        if (root._wanted && root._wanted.id === id && !root.open) return
        root._wanted = { id: id, from: from }
        root._tries = 0
        // After the files have been read: they may well have it.
        soon.restart()
    }
    Timer { id: soon; interval: 300; onTriggered: root._fetch() }
    Timer {
        interval: root._wait
        running: root.mayFetch && root._wanted !== null && !root.fetching && !soon.running
        onTriggered: root._fetch()
    }
    onNotesChanged: if (root._wanted && root.has(root._wanted.id)) root._wanted = null

    function _fetch() {
        if (!root.mayFetch || !root._wanted || root.fetching) return
        root._tries++
        indexProc.running = true
    }
    function _curl(urls) {
        return ["curl", "-sfL", "--proto", "=https", "--compressed", "--connect-timeout", "10", "--max-time", "30",
                "--max-filesize", "4000000", "-w", "\u001e"].concat(urls)
    }
    Process {
        id: indexProc
        command: root._curl([root.site + "/index.json"])
        stdout: StdioCollector {
            onStreamFinished: {
                const w = root._wanted
                if (!w) return
                const ids = R.wanted(String(this.text).split("\u001e")[0], root.notes, w.id, w.from)
                if (ids.length === 0) return        // no answer, or not on the site yet
                notesProc.command = root._curl(ids.map(x => root.site + "/" + x + ".json"))
                notesProc.running = true
            }
        }
    }
    Process {
        id: notesProc
        stdout: StdioCollector {
            onStreamFinished: {
                const got = R.parseFetched(this.text)
                if (Object.keys(got).length === 0) return
                root._cache = R.merge(root._cache, got)
                cacheFile.setText(R.serialize(root._cache))
            }
        }
    }
}
