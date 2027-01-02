pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../nexus"
import "liveupdate.js" as L

// ─── UpdateRunService ───────────────────────────────────────────────────────
// Updates Rime in the background, and says how far it is. One instance: the
// bar, its update panel, the launcher and Settings → Updates all start an
// update here and show the same one.
//
// start() asks rimed to run the system's own updater (rime-update.service).
// The shell holds no privilege: polkit asks for the password in a window of its
// own, which an ordinary window under Settings would be, so Settings steps
// aside while it is asked for. A system rimed cannot update (bootc, or a rimed
// from before this) gets `sudo rime update` in a terminal, as always.
//
// How far it is comes from the updater's own account,
// RIME_UPDATE_PROGRESS or /run/rime-live/progress.json, so an update started in
// a terminal, or by another desktop, shows here as well. liveupdate.js's
// doing() puts it in words.
// ────────────────────────────────────────────────────────────────────────────
Singleton {
    id: root

    readonly property string path: Quickshell.env("RIME_UPDATE_PROGRESS") || "/run/rime-live/progress.json"
    readonly property int rearmInterval: parseInt(Quickshell.env("RIME_UPDATE_REARM_MS") || "30000", 10)
    // The updater writes every 5 s at the latest: silent for this many of the
    // timer's turns, it is gone. Turns, not the clock: a laptop that slept
    // through the download wakes with an old file and a live updater.
    readonly property int beat: parseInt(Quickshell.env("RIME_UPDATE_BEAT_MS") || "5000", 10)
    readonly property int patience: 6

    // { phase, progress, message }: liveupdate.js doing() has what they mean.
    readonly property var run: {
        const p = root._progress
        if (root._asking) return { phase: "asking", progress: null, message: "" }
        if (p.ok && p.state === "running" && !root._gone) return { phase: "running", progress: p, message: "" }
        if (root._starting) return { phase: "starting", progress: null, message: "" }
        if (root._problem !== "") return { phase: "failed", progress: null, message: root._problem }
        if (!p.ok) return { phase: "", progress: null, message: "" }
        if (p.state === "running") return { phase: "failed", progress: p, message: "The update stopped before it was finished." }
        return { phase: p.state, progress: p, message: p.message }
    }
    readonly property var doing: L.doing(root.run)
    readonly property bool active: root.doing.on
    // The bar's words for it: what, how much of it, and how long that takes.
    readonly property string line: {
        const d = root.doing, p = root.run.progress
        const what = d.title.replace(/…$/, "") + (p && p.release ? " (Rime " + p.release + ")" : "")
        return [what].concat(p && p.step === "downloading" ? [d.amount, d.more] : []).filter(t => t !== "").join(", ")
    }

    property var    _progress: ({ ok: false })
    property bool   _gone: false
    property int    _quiet: 0
    property bool   _asking: false
    property bool   _starting: false
    property string _problem: ""
    property double _asked: 0          // ms, when the password was asked for
    property string _screen: ""
    property bool   _wasOpen: false

    // Update now. `screen`: where Settings opens to show it.
    function start(screen) {
        if (root._asking || root._starting || root.active) { root.show(screen); return }
        root._screen = screen || ""
        root._wasOpen = NexusState.open
        root._problem = ""
        root._asked = Date.now()
        root._asking = true
        ask.said = ""
        ask.running = true
        unheard.restart()
    }
    function show(screen) { NexusState.openAt("updates", screen || "") }

    Process {
        id: ask
        property string said: ""
        command: L.APPLY_ARGV
        environment: ({ LC_ALL: "C" })
        stderr: StdioCollector { id: words }
        onStarted: unheard.stop()
        onExited: code => root._answered(code, words.text)
    }
    // No busctl on this system: Quickshell says so in its log, and to nobody else.
    Timer { id: unheard; interval: 1500; onTriggered: if (root._asking && !ask.running) root._answered(127, "") }

    // Somebody who gave it a moment ago is not asked again: then Settings stays.
    Timer { interval: 300; running: root._asking; onTriggered: NexusState.aside = true }

    function _answered(code, text) {
        const r = L.applied(code, text, Date.now() - root._asked)
        root._asking = false
        NexusState.aside = false
        if (r.kind === "terminal") { DesktopExec.runInTerminal(L.UPDATE_ARGV); return }
        if (r.kind === "declined") return          // whoever closed the window knows
        if (r.kind === "ok") { root._starting = true; root._turns = 0; root._rearm() }
        else root._problem = r.message
        root.show(root._wasOpen ? NexusState.screenName : root._screen)
    }

    // Started, and not a word yet.
    property int _turns: 0
    Timer {
        interval: 500; repeat: true; running: root._starting
        onTriggered: {
            // An updater from before the progress file: the update is under way all the same.
            const there = LiveActivityService.installing && LiveActivityService.installVerb === "update"
            if (++root._turns > 40 && !there) {
                root._starting = false
                if (!root._told) root._problem = "The updater did not start. Its log is in journalctl -u rime-update."
            } else root._rearm()
        }
    }
    // The file is about the run asked for, not about the one before it.
    readonly property bool _told: root._progress.ok && root._progress.started * 1000 >= root._asked - 2000

    FileView {
        id: file
        path: root.path
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const p = L.parseProgress(String(text()))
            const was = root._progress
            root._progress = p
            // Read for the first time, and old: left by an updater that was killed.
            if (!was.ok) root._gone = p.ok && Math.abs(Date.now() / 1000 - p.updated) > 60
            else if (p.updated !== was.updated || p.started !== was.started) root._gone = false
            if (!root._gone) root._quiet = 0
            if (root._told || p.ok && p.state === "running" && !root._gone) { root._starting = false; root._problem = "" }
        }
        onLoadFailed: root._progress = ({ ok: false })
    }
    Timer {
        interval: root.beat; repeat: true
        running: root._progress.ok && root._progress.state === "running"
        onTriggered: if (++root._quiet >= root.patience) root._gone = true
    }

    // A directory that is not there yet cannot be watched (UpdateStateService
    // says more): look again now and then, and as soon as an updater runs.
    function _rearm() {
        file.watchChanges = false
        file.watchChanges = true
        file.reload()
    }
    Timer {
        interval: Math.max(250, root.rearmInterval); repeat: true
        running: !root._progress.ok
        onTriggered: root._rearm()
    }
    Connections {
        target: LiveActivityService
        function onInstallVerbChanged() { if (LiveActivityService.installVerb === "update" && !root._progress.ok) root._rearm() }
    }
}
