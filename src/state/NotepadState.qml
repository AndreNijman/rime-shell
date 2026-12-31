pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../"
import "../services/notepad.js" as Note

// ─────────────────────────────────────────────────────────────────────────────
// NotepadState — the notepad's note, its place on screen, and whether it is
// open (windows/Notepad.qml draws it, components/NotepadEditor.qml edits it).
//
// Kept apart from Popups for the reason NexusState is: everything in Popups is
// a transient surface that closes on a click outside and on any focus change.
// The notepad is a window you leave on screen while you work in another one.
//
// ── Where the note lives ────────────────────────────────────────────────────
//
//   $XDG_STATE_HOME/rime-shell/notepad/notepad.json   the note and the pad's place
//   $XDG_STATE_HOME/rime-shell/notepad/images/        pasted pictures, by content
//
// ($XDG_STATE_HOME defaults to ~/.local/state, where the shell keeps its other
// state.) The directory is 0700: a note is private. Nothing is read until the
// pad is first opened, so a session that never opens it reads nothing and
// writes nothing.
//
// ── Not losing words ────────────────────────────────────────────────────────
//
// An edit is handed over at most 100 ms after it happens (windows/Notepad.qml
// batches keystrokes that long) and written at once, not 100 ms after the
// typing stops: a debounce that restarts on every key would never write while
// somebody types without pausing, and a shell killed then would lose all of
// it. A change of the pad's place or size waits 300 ms the same way. Every
// write goes to a temporary file in the same directory, renamed over the old
// one (the helper's `save-text … state 600`), so a kill mid-write leaves the
// previous note, not half of one, and the file is 0600. Closing the pad
// writes at once.
//
// Quitting. SIGTERM runs no QML at all (measured, Quickshell 0.3.2), and a
// session that ends (logind's terminate-session, the compositor exiting)
// ends the shell that way, so what is not on disk then is lost: at most the
// last 100 ms of typing plus one helper write (about 13 ms for 200 KB). The
// shell's own Log Out, Shut Down, Reboot, Suspend and the rest (ConfirmDialog,
// PowerMenu, the launcher's session actions) go through beforePower(): the
// note is written first by a FileView write off the UI thread, and the action
// runs when that write is done or after 200 ms, whichever is first, and also
// when anything here throws. The notepad can delay a power action by at most
// 200 ms and never stop one. A graceful quit (`quickshell kill`, Qt.quit)
// destroys the window, which calls flushNow(): a synchronous FileView write
// (temp file and rename) of whatever is not on disk yet, the window's pending
// edit included. Neither this singleton's onDestruction nor
// Qt.application.aboutToQuit ran on `quickshell kill` (measured), so neither
// is relied on.
//
// Every write carries a generation, one higher than the last ("gen" in the
// JSON, read back at load). The helper's `state` mode leaves a file whose
// generation is at least its own and prints `superseded`, so a helper write
// that started earlier cannot put older text over a later one, whichever
// order they ran in. What remains is the moment between the helper reading
// the file's generation and its rename: microseconds, against a write that
// would have to land in exactly that moment.
//
// A write that fails keeps the note unsaved: it is tried again after 1, 2,
// 4… seconds (at most 30) while the pad is open, and the pad says "Not
// saved" with the reason until one succeeds. That holds for every writer: a
// note counts as written only when its write reported success. Nothing is written when nothing
// changed, so opening the pad writes nothing.
//
// ── Reading it ──────────────────────────────────────────────────────────────
//
// The first open reads the file through the helper, which tells "not there"
// (a new, empty note) from "could not be read". A note that could not be read
// is never written over: the pad shows why, takes no typing, and offers to
// try again. A file that is there but does not hold a version-1 note (empty,
// as a crash between create and write leaves it; not JSON; the wrong shape)
// is copied aside, byte for byte, as notepad.json.unreadable-<time> (never
// over an earlier copy; the newest 5 are kept, older ones are deleted) before
// anything is written in its place; while such a copy exists, stored pictures
// are not garbage-collected, because the note that used them is in it, and
// the pad says so and offers to delete it. Two more cases keep a copy, for
// the same reason. A version-1 note from which something had to be dropped
// (an object of an unknown type, a count that does not match) is copied
// before the trimmed note can be written over it. No note at all, with stored
// pictures beside it (the note was lost, the pictures restored), keeps an
// empty copy as a marker, so the first write of a new note does not let the
// next start collect every picture. A note written by a newer Rime Shell (a
// higher version, read after a rollback) is not read at all: the pad says so,
// takes no typing, and nothing is written or collected.
// ─────────────────────────────────────────────────────────────────────────────
QtObject {
    id: root

    property bool open: false
    // The pad holds the keyboard. While open and not holding it stays on
    // screen and takes clicks on itself only (windows/Notepad.qml).
    property bool holding: false
    // Set on first open and never cleared: what builds the window (shell.qml).
    property bool built: false

    // Which output the pad is on, and where it shows once that output may have
    // gone (NexusState has the same fallback, for the same reason).
    property string screenName: ""
    readonly property string effectiveScreen: {
        const want = root.screenName
        const live = Quickshell.screens
        for (let i = 0; i < live.length; i++)
            if (live[i].name === want) return want
        return live.length > 0 ? live[0].name : want
    }
    readonly property var screen: {
        const live = Quickshell.screens
        for (let i = 0; i < live.length; i++)
            if (live[i].name === root.effectiveScreen) return live[i]
        return live.length > 0 ? live[0] : null
    }

    // ── Paths ────────────────────────────────────────────────────────────────
    readonly property string home: Quickshell.env("HOME") || ""
    readonly property string dir: {
        const x = Quickshell.env("XDG_STATE_HOME")
        return (x && x.charAt(0) === "/" ? x : root.home + "/.local/state") + "/rime-shell/notepad"
    }
    readonly property string imageDir: root.dir + "/images"
    readonly property string statePath: root.dir + "/notepad.json"
    readonly property string helper: Quickshell.shellDir + "/src/scripts/notepad.sh"

    // ── The note ─────────────────────────────────────────────────────────────
    // "" (not read yet), "loading", "ok", "missing" (a new note), "corrupt"
    // (not a version-1 note; a copy was kept), "newer" (a version this shell
    // does not know), "error" (could not be read).
    property string loadState: ""
    property string loadError: ""
    property int unreadableCopies: 0
    // What kept a copy in this session: "trimmed", "pictures" or "" (a note
    // that did not parse, or a copy from before). keptPictures: how many.
    property string keptWhy: ""
    property int keptPictures: 0
    // A version-1 note read with nothing dropped from it: the only load that
    // says which stored pictures are in use (Note.gcAllowed).
    property bool loadClean: false
    readonly property bool ready: root.loadState === "ok" || root.loadState === "missing" || root.loadState === "corrupt"
    readonly property bool writable: root.ready
    property var note: ({ text: "", objects: [] })
    property var view: Note.defaultView()
    // True once everything in the note is in a file the user saved or opened,
    // and not edited since: Open file asks before replacing it otherwise.
    property bool savedSinceEdit: false
    // Why the last write of the note failed; "" once one succeeds.
    property string saveError: ""

    // ── Open and close ───────────────────────────────────────────────────────
    function openAt(screen) {
        if (LockState.sealed) return
        root.load()
        if (screen && screen !== "") root.screenName = screen
        root.built = true
        root.open = true
        root.holding = true
        if (root.saveError !== "") root.flush()
    }

    function close() {
        if (!root.open) return
        root.open = false
        root.holding = false
        root.flush()
        retryTimer.stop()
    }

    // The shortcut: open it where the user is; give the keys back to a pad
    // that is on screen but not holding them; close a pad that has them.
    function toggle(screen) {
        if (root.open && root.holding) root.close()
        else if (root.open) root.hold()
        else root.openAt(screen)
    }

    function hold()    { if (root.open) root.holding = true }
    function letGo() { root.holding = false }

    // ── Reading ──────────────────────────────────────────────────────────────
    function load() {
        if (root.loadState === "loading" || root.ready) return
        root.loadState = "loading"
        root.loadError = ""
        // What an earlier shell left (import staging folders, temporary files
        // of killed writes), once, before this one can have started either.
        if (!root._swept) {
            root._swept = true
            Quickshell.execDetached(["bash", root.helper, "sweep", root.dir, root.statePath])
        }
        readProc.command = ["bash", root.helper, "read-state", root.dir, root.statePath]
        readProc.running = true
    }

    property bool _swept: false
    property Process readProc: Process {
        stdout: StdioCollector { onStreamFinished: root._read(String(this.text)) }
    }

    function _read(out) {
        const r = Note.parseReadState(out)
        root.unreadableCopies = r.copies
        if (r.kind === "error") {
            root.loadState = "error"
            root.loadError = r.reason
            return
        }
        if (r.kind === "missing") {
            root.note = Note.emptyState().note
            root._lastWritten = Note.serializeState(Note.emptyState())
            root._gen = 0
            root.loadClean = false
            if (r.pictures > 0 && r.copies === 0) {
                // Pictures with no note: an empty marker before a new note
                // can be written, or the next start would collect them all.
                root._keep("pictures", r.pictures)
                return
            }
            root.loadState = "missing"
            return
        }
        const p = Note.parseState(r.raw)
        if (p.kind === "newer") {
            root.loadState = "newer"
            root.loadError = "This note was written by a newer Rime Shell (format " + p.version
                + "). It is left as it is; update Rime Shell to edit it"
            return
        }
        root.note = p.state.note
        root.view = p.state.view
        root.loadClean = p.kind === "ok" && p.clean
        // Later writes go above whatever generation the file carries.
        root._gen = Math.max(p.gen, Note.fileGen(r.raw))
        // What is on disk now, as this would write it: no write until it differs.
        root._lastWritten = Note.serializeState(p.state)
        if (p.kind === "ok" && p.clean) {
            root.loadState = "ok"
            return
        }
        // Kept aside, byte for byte, before anything may be written over it:
        // a note that did not parse, or one that lost something on the way in.
        root._keep(p.kind === "ok" ? "trimmed" : "corrupt", 0)
    }

    function _keep(why, pictures) {
        keepProc.why = why
        keepProc.pictures = pictures
        keepProc.command = ["bash", root.helper, "keep-unreadable", root.statePath].concat(why === "pictures" ? ["--empty"] : [])
        keepProc.running = true
    }

    property Process keepProc: Process {
        property string why: ""
        property int pictures: 0
        stdout: StdioCollector {
            onStreamFinished: {
                const line = String(this.text).split("\n")[0]
                const why = keepProc.why
                if (line.indexOf("ok ") === 0) {
                    root.unreadableCopies = Math.max(1, Number(line.split(" ")[2]) || root.unreadableCopies + 1)
                    root.keptWhy = why === "corrupt" ? "" : why
                    root.keptPictures = keepProc.pictures
                    if (why === "corrupt") root._lastWritten = ""
                    root.loadState = why === "corrupt" ? "corrupt" : why === "pictures" ? "missing" : "ok"
                    console.warn("NotepadState: " + (why === "corrupt" ? root.statePath + " did not parse"
                        : why === "trimmed" ? "part of " + root.statePath + " could not be read"
                        : "no note, but " + keepProc.pictures + " stored pictures") + "; kept " + line.split(" ")[1])
                } else {
                    root.loadState = "error"
                    root.loadError = why === "corrupt" ? "it did not parse, and a copy of it could not be kept"
                        : why === "trimmed" ? "part of it could not be read, and a copy of it could not be kept"
                        : "there is no note but there are stored pictures, and a marker for them could not be kept"
                }
            }
        }
    }

    // The kept copies of notes that could not be read: thrown away when the
    // user says so, after which stored pictures can be collected again (at
    // the next start, against a clean note).
    function discardKept() {
        if (discardProc.running) return
        discardProc.command = ["bash", root.helper, "discard-unreadable", root.statePath]
        discardProc.running = true
    }
    property Process discardProc: Process {
        stdout: StdioCollector {
            onStreamFinished: { if (String(this.text).indexOf("ok") === 0) { root.unreadableCopies = 0; root.keptWhy = "" } }
        }
    }
    function showKept() { Quickshell.execDetached(["xdg-open", root.dir]) }

    // ── Writing ──────────────────────────────────────────────────────────────
    // The editor's note, written now (windows/Notepad.qml already waited
    // up to 100 ms to batch keystrokes).
    function commitNote(model) {
        root.note = model
        root.flush()
    }

    function setView(patch) {
        root.view = Object.assign({}, root.view, patch)
        if (!writeTimer.running) writeTimer.start()
    }

    // What is on disk, as serializeState gives it (no generation): set only
    // by a write that reported success.
    property string _lastWritten: ""
    // The generation of the last write started (or of the file read).
    property int _gen: 0
    // The open window, which may hold an edit not handed over yet.
    property QtObject pendingOwner: null
    property string _inflight: ""
    property string _inflightText: ""
    property bool _again: false
    property int _attempt: 0

    function _nextGen() { root._gen += 1; return root._gen }

    function flush() {
        writeTimer.stop()
        if (!root.writable) return
        const st = { note: root.note, view: root.view }
        const s = Note.serializeState(st)
        if (s === root._lastWritten) return
        if (writeProc.running) { root._again = true; return }
        const g = root._nextGen()
        root._inflight = s
        root._inflightText = Note.stateFileText(st, g)
        writeProc.command = ["bash", root.helper, "save-text", root.statePath, "state", "600", String(g)]
        writeProc.running = true
    }

    property Timer writeTimer: Timer {
        interval: 300
        onTriggered: root.flush()
    }
    property Timer retryTimer: Timer {
        onTriggered: root.flush()
    }

    property Process writeProc: Process {
        stdinEnabled: true
        onStarted: {
            writeProc.write(root._inflightText)
            writeProc.stdinEnabled = false
        }
        stdout: StdioCollector { onStreamFinished: root._wrote(String(this.text)) }
        onExited: {
            writeProc.stdinEnabled = true
            if (root._again) { root._again = false; root.flush() }
        }
    }

    function _wrote(out) {
        const r = Note.parseSaved(out)
        if (r.superseded) {
            // A later write of this shell's landed first; it stays, and that
            // writer reports its own result. A generation above any this
            // shell has used is not one of its writes (a restored or copied
            // file): count on from it and write again, or nothing would ever
            // land while the pad said saved.
            if (r.gen > root._gen) {
                root._gen = r.gen
                root._again = true
            }
            return
        }
        if (r.ok) {
            root._written(root._inflight)
            return
        }
        root._again = false
        root._failed(r.reason)
    }

    function _written(s) {
        root._lastWritten = s
        root._attempt = 0
        root.saveError = ""
        retryTimer.stop()
    }

    // Kept unsaved, said so, and tried again while the pad is open.
    function _failed(reason) {
        root._attempt += 1
        root.saveError = reason
        console.warn("NotepadState: the note was not written: " + reason)
        if (root.open) {
            retryTimer.interval = Note.retryDelay(root._attempt)
            retryTimer.restart()
        }
    }

    // Only for the last write, which has to finish before the process does.
    // A blocking write emits saved or saveFailed before setText returns
    // (Quickshell's FileView::saveSync).
    property bool _syncSaved: false
    property string _syncError: ""
    property FileView stateFile: FileView {
        path: ""
        preload: false
        atomicWrites: true
        blockWrites: true
        watchChanges: false
        printErrors: false
        onSaved: root._syncSaved = true
        onSaveFailed: function (error) { root._syncError = FileViewError.toString(error) }
    }

    // The window going away (a reload, the shell exiting): the last edit, on
    // disk now and synchronously, because nothing may run after this. Never
    // when the note is read-only (not read, newer, unreadable). Marked written
    // only if the write said so; otherwise the note stays unsaved and is
    // retried, which matters when the shell lives on (a reload).
    function flushNow(model) {
        if (model) root.note = model
        writeTimer.stop()
        if (!root.writable) return
        const st = { note: root.note, view: root.view }
        const s = Note.serializeState(st)
        if (s === root._lastWritten) return
        stateFile.path = root.statePath
        root._syncSaved = false
        root._syncError = ""
        stateFile.setText(Note.stateFileText(st, root._nextGen()))
        if (!root._syncSaved) {
            root._failed(root._syncError !== "" ? root._syncError : "the note could not be written")
            return
        }
        root._written(s)
        // FileView keeps an existing file's mode; a first write would get the
        // umask's. The folder is 0700 either way; this makes the file 0600 too.
        Quickshell.execDetached(["chmod", "600", "--", root.statePath])
    }

    // ── Before a power action ────────────────────────────────────────────────
    // `action` runs once: when the note is on disk (or its write failed), or
    // 200 ms after this call, whichever is first; at once if there is nothing
    // to write, if a write from an earlier call is still running, or if
    // anything here throws (Note.gate). The write is a FileView write on
    // Quickshell's thread pool, so a stalled disk holds neither the UI nor the
    // action. It has its own FileView: a second write on the same one would
    // wait for the first, on the UI thread (FileView::cancelAsync).
    function beforePower(action) {
        Note.gate(root._writeBeforePower, action, function (go) {
            root._powerWaiting = root._powerWaiting.concat([{ go: go, at: Date.now() + 200 }])
            powerCap.start()
        })
    }

    property var _powerWaiting: []
    property Timer powerCap: Timer {
        interval: 20
        repeat: true
        onTriggered: {
            const now = Date.now()
            const due = root._powerWaiting.filter(function (w) { return w.at <= now })
            root._powerWaiting = root._powerWaiting.filter(function (w) { return w.at > now })
            if (root._powerWaiting.length === 0) powerCap.stop()
            for (let i = 0; i < due.length; i++) due[i].go()
        }
    }

    property bool _preBusy: false
    property string _preContent: ""
    property var _preDone: null
    property FileView preFile: FileView {
        path: root.statePath
        preload: false
        atomicWrites: true
        blockWrites: false
        watchChanges: false
        printErrors: false
        onSaved: root._preFinished(true, "")
        onSaveFailed: function (error) { root._preFinished(false, FileViewError.toString(error)) }
    }

    function _writeBeforePower(done) {
        const w = root.pendingOwner
        const m = w ? w.takePending() : null
        if (m) root.note = m
        writeTimer.stop()
        if (!root.writable) return false
        // The earlier write is still running: this edit goes the usual way.
        if (root._preBusy) { root.flush(); return false }
        const st = { note: root.note, view: root.view }
        const s = Note.serializeState(st)
        if (s === root._lastWritten) return false
        root._preBusy = true
        root._preContent = s
        root._preDone = done
        preFile.setText(Note.stateFileText(st, root._nextGen()))
        return true
    }

    function _preFinished(ok, reason) {
        root._preBusy = false
        if (ok) {
            root._written(root._preContent)
            Quickshell.execDetached(["chmod", "600", "--", root.statePath])
            // An edit since, or a helper write this one landed after: the
            // note as it is now goes to disk too (nothing when they match).
            root.flush()
        } else {
            root._failed(reason)
        }
        const done = root._preDone
        root._preDone = null
        if (done) done()
    }

    // A reload or the shell exiting: whatever is pending goes to disk now, and
    // synchronously, because nothing will run after this.
    Component.onDestruction: root.flushNow(null)
}
