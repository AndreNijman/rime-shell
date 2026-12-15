pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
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
// shell's own Log Out, Shut Down, Reboot and Suspend (ConfirmDialog,
// PowerMenu) call flushAll() first, so those lose nothing. A graceful quit
// (`quickshell kill`, Qt.quit) destroys the window, which calls flushNow():
// a synchronous FileView write (temp file and rename) of whatever is not on
// disk yet, the window's pending edit included. Neither this singleton's
// onDestruction nor Qt.application.aboutToQuit ran on `quickshell kill`
// (measured), so neither is relied on. A helper write still running then finds the state file replaced
// and leaves it (`superseded`), so it cannot put older text back.
//
// A write that fails keeps the note unsaved: it is tried again after 1, 2,
// 4… seconds (at most 30) while the pad is open, and the pad says "Not
// saved" with the reason until one succeeds. Nothing is written when nothing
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
// over an earlier copy; the newest 5 are kept) before anything is written in
// its place; while such a copy exists, stored pictures are not
// garbage-collected, because the note that used them is in it, and the pad
// says so and offers to discard it. A note written by a newer Rime Shell (a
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
        readProc.command = ["bash", root.helper, "read-state", root.dir, root.statePath]
        readProc.running = true
    }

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
            root.loadClean = false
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
        // What is on disk now, as this would write it: no write until it differs.
        root._lastWritten = Note.serializeState(p.state)
        if (p.kind === "ok") {
            root.loadState = "ok"
            return
        }
        // Kept aside, byte for byte, before anything may be written over it.
        keepProc.command = ["bash", root.helper, "keep-unreadable", root.statePath]
        keepProc.running = true
    }

    property Process keepProc: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                const line = String(this.text).split("\n")[0]
                if (line.indexOf("ok ") === 0) {
                    root.unreadableCopies = Math.max(1, Number(line.split(" ")[2]) || root.unreadableCopies + 1)
                    root._lastWritten = ""
                    root.loadState = "corrupt"
                    console.warn("NotepadState: " + root.statePath + " did not parse; kept it as " + line.split(" ")[1])
                } else {
                    root.loadState = "error"
                    root.loadError = "it did not parse, and a copy of it could not be kept"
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
            onStreamFinished: { if (String(this.text).indexOf("ok") === 0) root.unreadableCopies = 0 }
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

    property string _lastWritten: ""
    // The open window, which may hold an edit not handed over yet.
    property QtObject pendingOwner: null
    property string _inflight: ""
    property bool _again: false
    property int _attempt: 0

    function flush() {
        writeTimer.stop()
        if (!root.writable) return
        const s = Note.serializeState({ note: root.note, view: root.view })
        if (s === root._lastWritten) return
        if (writeProc.running) { root._again = true; return }
        root._inflight = s
        writeProc.command = ["bash", root.helper, "save-text", root.statePath, "state", "600"]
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
            writeProc.write(root._inflight)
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
            // flushNow() wrote a newer note while this one ran; that one stays.
            root._attempt = 0
            root.saveError = ""
            return
        }
        if (r.ok) {
            root._lastWritten = root._inflight
            root._attempt = 0
            root.saveError = ""
            retryTimer.stop()
            return
        }
        root._again = false
        root._attempt += 1
        root.saveError = r.reason
        console.warn("NotepadState: the note was not written: " + r.reason)
        if (root.open) {
            retryTimer.interval = Note.retryDelay(root._attempt)
            retryTimer.restart()
        }
    }

    // Only for the last write, which has to finish before the process does.
    property FileView stateFile: FileView {
        path: ""
        preload: false
        atomicWrites: true
        blockWrites: true
        watchChanges: false
        printErrors: false
    }

    // Everything not on disk yet, synchronously: the window's pending edit and
    // any write still waiting or running. Called before the shell's own
    // session-ending actions.
    function flushAll() {
        const w = root.pendingOwner
        root.flushNow(w ? w.takePending() : null)
    }

    // The window going away (a reload, the shell exiting) or flushAll(): the
    // last edit, on disk now and synchronously, because nothing may run after
    // this. Never when the note is read-only (not read, newer, unreadable).
    function flushNow(model) {
        if (model) root.note = model
        writeTimer.stop()
        if (!root.writable) return
        const s = Note.serializeState({ note: root.note, view: root.view })
        if (s === root._lastWritten) return
        stateFile.path = root.statePath
        stateFile.setText(s)
        root._lastWritten = s
        // FileView keeps an existing file's mode; a first write would get the
        // umask's. The folder is 0700 either way; this makes the file 0600 too.
        Quickshell.execDetached(["chmod", "600", "--", root.statePath])
    }

    // A reload or the shell exiting: whatever is pending goes to disk now, and
    // synchronously, because nothing will run after this.
    Component.onDestruction: root.flushNow(null)
}
