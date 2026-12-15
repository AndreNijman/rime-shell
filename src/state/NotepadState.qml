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
// An edit is written at most 250 ms after it happens (windows/Notepad.qml
// batches keystrokes that long), not 250 ms after the typing stops: a
// debounce that restarts on every key would never write while somebody types
// without pausing, and a shell killed then would lose all of it. A change of
// the pad's place or size waits 300 ms the same way. Every write is FileView's atomic write (a temporary file renamed over
// the old one), so a kill mid-write leaves the previous note, not half of
// one. Closing the pad and the shell going away write at once.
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
    property bool loaded: false
    property var note: ({ text: "", objects: [] })
    property var view: Note.defaultView()
    // True once the note was written to a file or read from one and not
    // edited since: Open file asks before replacing it otherwise.
    property bool savedSinceEdit: false

    // ── Open and close ───────────────────────────────────────────────────────
    function openAt(screen) {
        root.load()
        if (screen && screen !== "") root.screenName = screen
        root.built = true
        root.open = true
        root.holding = true
    }

    function close() {
        if (!root.open) return
        root.open = false
        root.holding = false
        root.flush()
    }

    // The shortcut: open it where the user is; give the keys back to a pad
    // that is on screen but not holding them; close a pad that has them.
    function toggle(screen) {
        if (root.open && root.holding) root.close()
        else if (root.open) root.hold()
        else root.openAt(screen)
    }

    function hold()    { if (root.open) root.holding = true }
    function release() { root.holding = false }

    // ── Reading and writing ──────────────────────────────────────────────────
    function load() {
        if (root.loaded) return
        root.loaded = true
        // 0700 before the first write lands in it.
        Quickshell.execDetached(["sh", "-c", "mkdir -p \"$1\" && chmod 700 \"$1\"", "sh", root.dir])
        stateFile.path = root.statePath
        // blockLoading: text() waits for the read. A file that is not there
        // yet reads as "", which is an empty note.
        const raw = stateFile.text() || ""
        const r = Note.parseState(raw)
        if (r.corrupt) {
            // Kept beside it rather than written over: one bad byte must not
            // cost the note.
            badCopy.path = root.statePath + ".unreadable"
            badCopy.setText(raw)
            console.warn("NotepadState: " + root.statePath + " did not parse; kept it as notepad.json.unreadable")
        }
        root.note = r.state.note
        root.view = r.state.view
    }

    // The editor's note, written now (windows/Notepad.qml already waited up
    // to 250 ms to batch keystrokes).
    function commitNote(model) {
        root.note = model
        root._dirty = true
        root.flush()
    }

    function setView(patch) {
        root.view = Object.assign({}, root.view, patch)
        root._schedule()
    }

    property bool _dirty: false
    function _schedule() {
        root._dirty = true
        if (!writeTimer.running) writeTimer.start()
    }

    function flush() {
        writeTimer.stop()
        if (!root._dirty || !root.loaded) return
        root._dirty = false
        stateFile.setText(Note.serializeState({ note: root.note, view: root.view }))
    }

    property Timer writeTimer: Timer {
        interval: 300
        onTriggered: root.flush()
    }

    property FileView stateFile: FileView {
        // Empty until the first open: no read at shell start.
        path: ""
        blockLoading: true
        atomicWrites: true
        watchChanges: false
        printErrors: false
        onSaveFailed: function (error) { console.warn("NotepadState: the note was not written: " + error) }
    }
    property FileView badCopy: FileView { path: ""; printErrors: false; watchChanges: false }

    // A reload or the shell exiting: whatever is pending goes to disk now, and
    // synchronously, because nothing will run after this.
    Component.onDestruction: {
        stateFile.blockWrites = true
        root.flush()
    }
}
