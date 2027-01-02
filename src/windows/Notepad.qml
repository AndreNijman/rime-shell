import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../"
import "../components"
import "../components/config"
import "../components/controls"
import "../nexus"
import "../services/notepad.js" as Note

// ─────────────────────────────────────────────────────────────────────────────
// Notepad — a pad of text that stays on screen while you work.
//
// Opened with SUPER+SHIFT+N (`notepad-toggle`, KeybindService) or the Notepad
// tile on the Dashboard's Home. Dragged by its header, or with SUPER held
// anywhere on it, resized from any edge or corner; its place, its size and its text survive closing it, a shell
// restart and a reboot (NotepadState).
//
// ── Two states while open ───────────────────────────────────────────────────
//
// HOLDING: it has the keyboard. The compositor gives keys to a layer surface
// only if it asks for them exclusively (OnDemand is granted on a click, if at
// all: ClipboardPopup measured typed keys reaching nothing), and Hyprland pins
// the pointer to a surface holding them. So while holding, the window is the
// whole screen and its input region is the whole screen too: a click outside
// the pad lands on `outside`, which lets go of the keyboard
// (tests/check-exclusive-focus.sh holds every surface to that).
//
// RESTING: after that click the pad stays where it is and takes no keys, and
// the window shrinks to the pad (and the room its shadow needs): no surface
// covers the rest of the output, so nothing there is composited for it or
// can be taken by it. A press on the pad, or the shortcut, gives it the keys
// back; that press only does that (the window grows back to the output under
// it, and a drag or a click begun across the change would land somewhere
// else). This is also the state files can be dragged into it in: while the
// pad holds the pointer, no drag from another window can start. SUPER+drag does
// move a resting pad: it follows once the window has grown, and takes the keys
// back as it is put down (`superDrag`). A resting
// pad unmaps while a fullscreen window covers its output, as the bar does
// (TopBar.qml): it is on the overlay layer, which is above a fullscreen game.
//
// Escape, the close button and the shortcut while holding close it. Closing
// keeps the text; it is written to disk as it closes.
//
// Until NotepadState has read the saved note the pad shows it is waiting and
// takes no typing; if the note could not be read it says why, offers to try
// again, and writes nothing.
//
// ── Cost ────────────────────────────────────────────────────────────────────
//
// Built on the first open (shell.qml's loader) and kept, so undo survives a
// close. Closed, the window is unmapped and nothing in it runs: no timer, no
// animation, no process. A session that never opens the pad never builds it.
// ─────────────────────────────────────────────────────────────────────────────
PanelWindow {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForScreen(root.screen) }   // P1-040: this output's sizes

    screen: NotepadState.screen

    DialogLifecycle { id: life; name: "notepad"; open: NotepadState.open }

    color: "transparent"
    visible: life.mapped && !(life.open && !root.grabbing && ShellState.fullscreenCovers(NotepadState.effectiveScreen))

    // The whole output while holding (see the header); the pad while resting.
    // Closing or closed it is the whole output again (and takes no input):
    // the window is only ever resized while it is mapped, because a layer
    // surface that was shrunk as it unmapped came back at the small size.
    anchors.top: true
    anchors.left: true
    anchors.right: root.grabbing || root.carried || !life.open
    anchors.bottom: root.grabbing || root.carried || !life.open
    readonly property bool full: root.grabbing || root.carried || !life.open
    margins.left: root.full ? 0 : root.restX
    margins.top: root.full ? 0 : root.restY
    implicitWidth: root.padW + 2 * root.shade
    implicitHeight: root.padH + 2 * root.shade
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "rime-notepad"

    // Holding the keyboard (see the header). One condition for the grab, the
    // input region and the catcher, so they cannot disagree.
    readonly property bool grabbing: NotepadState.open && NotepadState.holding
    // A resting pad on the move (`superDrag`): the whole output, without keys.
    readonly property bool carried: NotepadState.open && superDrag.carrying
    WlrLayershell.keyboardFocus: root.grabbing ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    MouseArea {
        id: outside
        anchors.fill: parent
        enabled: root.grabbing
        acceptedButtons: Qt.AllButtons
        onClicked: NotepadState.letGo()
    }

    // Holding: the whole window. Resting: the pad. Closing: nothing, so a pad
    // fading out does not eat the click that follows it.
    mask: Region { item: root.grabbing ? outside : root.carried ? superDrag.ground : (life.open ? card : null) }

    // Another surface that takes the keyboard gets it: the pad lets go.
    Connections {
        target: Popups
        function onAnyOpenChanged() { if (Popups.anyOpen) NotepadState.letGo() }
    }
    Connections {
        target: NexusState
        function onOpenChanged() { if (NexusState.open) NotepadState.letGo() }
    }
    Connections {
        target: NotepadState
        function onHoldingChanged() { if (NotepadState.holding) root._takeFocus() }
        function onOpenChanged() {
            if (NotepadState.open) { root.place(); root._takeFocus() }
            else { root.prompt = ""; root.sync() }
        }
    }

    function _takeFocus() {
        Qt.callLater(function () {
            if (root.prompt === "open" || root.prompt === "save") field.forceActiveFocus()
            else editor.focusText()
        })
    }

    // ── Place and size ───────────────────────────────────────────────────────
    readonly property var minSize: ({ w: theme.px(420), h: theme.px(240) })
    readonly property int edgeMargin: theme.px(8)
    // The pad, in the output's coordinates.
    property int padX: 0
    property int padY: 0
    property int padW: root.minSize.w
    property int padH: root.minSize.h
    // Room around a resting pad for its shadow, and where that window starts.
    readonly property int shade: theme.px(28)
    readonly property int restX: Math.max(0, root.padX - root.shade)
    readonly property int restY: Math.max(0, root.padY - root.shade)
    readonly property int areaW: root.screen ? root.screen.width : 0
    readonly property int areaH: root.screen ? root.screen.height : 0

    function place() {
        if (root.areaW < 2 || root.areaH < 2) return
        const r = Note.clampRect(NotepadState.view, { w: root.areaW, h: root.areaH }, root.minSize, root.edgeMargin)
        root.padX = r.x; root.padY = r.y; root.padW = r.w; root.padH = r.h
    }
    function remember() {
        NotepadState.setView({ x: root.padX, y: root.padY, w: root.padW, h: root.padH })
    }
    function moveTo(x, y) {
        root.padX = Math.round(Math.max(0, Math.min(root.areaW - root.padW, x)))
        root.padY = Math.round(Math.max(0, Math.min(root.areaH - root.padH, y)))
    }
    // (`on`: said again when its monitor moves in the layout)
    readonly property var placed: life.open && root.visible ? ({ x: root.padX, y: root.padY, w: root.padW, h: root.padH, on: [root.screen?.x, root.screen?.y] }) : null
    onPlacedChanged: CompositorService.placeShellWindow("notepad", "rime-notepad", root.screen, root.placed)
    // A monitor change (a different resolution, a different output) puts it
    // back on screen.
    onAreaWChanged: if (life.open) root.place()
    onAreaHChanged: if (life.open) root.place()

    // ── The note, kept in step with NotepadState ─────────────────────────────
    // At most 100 ms behind the editor, then written at once (NotepadState):
    // a shell killed (SIGTERM runs no QML) loses at most that and one write.
    // Building the model costs 1.7 ms for a 200 KB note, so this is not per key.
    Timer {
        id: syncTimer
        interval: 100
        onTriggered: NotepadState.commitNote(editor.model())
    }
    // The edit not handed over yet, for NotepadState.beforePower().
    function takePending() {
        if (!syncTimer.running) return null
        syncTimer.stop()
        return editor.model()
    }
    function sync() {
        if (!syncTimer.running) return
        syncTimer.stop()
        NotepadState.commitNote(editor.model())
    }
    // A reload or the shell quitting destroys the window: whatever is not on
    // disk yet (an edit inside its 100 ms, a write waiting or running) goes
    // now. Nothing is written when nothing changed.
    Component.onDestruction: {
        CompositorService.placeShellWindow("notepad", "rime-notepad", null, null)
        NotepadState.flushNow(root.takePending())
        if (NotepadState.pendingOwner === root) NotepadState.pendingOwner = null
    }

    // ── Prompts and the status line ──────────────────────────────────────────
    // "", "save", "open", "replace" (the file would replace unsaved text),
    // "overwrite" (the file exists).
    property string prompt: ""
    property string pendingPath: ""
    property string promptError: ""
    property string lastPath: ""
    property string status: ""
    property bool offerUndo: false

    function say(text, undo) {
        root.status = text
        root.offerUndo = undo === true
        statusTimer.restart()
    }
    Timer { id: statusTimer; interval: 5000; onTriggered: { root.status = ""; root.offerUndo = false } }

    readonly property string home: NotepadState.home
    property string documents: ""
    function _docs() {
        if (root.documents === "") {
            userDirs.path = root.home + "/.config/user-dirs.dirs"
            root.documents = Note.documentsDir(root.home, userDirs.text() || "")
        }
        return root.documents
    }
    FileView { id: userDirs; blockLoading: true; printErrors: false; watchChanges: false }

    function askSave() {
        root.prompt = "save"
        root.promptError = ""
        const m = editor.model()
        const base = root.lastPath !== "" ? root.lastPath
                   : root._docs() + "/" + Note.defaultFileName(new Date(), Note.saveExt(m))
        field.text = Note.shortPath(Note.offerName(base, m), root.home)
        Qt.callLater(function () {
            field.forceActiveFocus()
            // The name selected, not the folder: typing replaces it.
            const n = Note.baseName(field.text)
            field.select(field.text.length - n.length, field.text.length - (Note.extOf(n) !== "" ? Note.extOf(n).length + 1 : 0))
        })
    }
    function askOpen() {
        root.prompt = "open"
        root.promptError = ""
        field.text = Note.shortPath(root._docs(), root.home) + "/"
        Qt.callLater(function () { field.forceActiveFocus(); field.cursorPosition = field.text.length })
    }
    function cancelPrompt() {
        root.prompt = ""
        root.promptError = ""
        editor.focusText()
    }

    function _fieldPath() { return Note.resolvePath(field.text, root.home, root._docs()) }

    function commitPrompt() {
        if (!NotepadState.ready) return
        const p = root._fieldPath()
        if (p === "") { root.promptError = "Type a file name."; return }
        root.pendingPath = p
        probe.mode = root.prompt
        probe.command = ["bash", NotepadState.helper, "probe", p]
        probe.running = true
    }

    property var pendingProbe: null
    Process {
        id: probe
        property string mode: ""
        stdout: StdioCollector {
            onStreamFinished: {
                const pr = Note.parseProbe(String(this.text))
                const p = root.pendingPath
                root.pendingProbe = pr
                if (probe.mode === "save") {
                    const d = Note.saveDecision(p, pr)
                    if (d.action === "refuse") root.promptError = d.reason
                    else if (d.action === "confirm") { root.prompt = "overwrite"; root.promptError = d.reason; confirmBtn.forceActiveFocus() }
                    else root.writeFile(p, "new")
                } else if (probe.mode === "open") {
                    const d = Note.openDecision(p, pr)
                    if (d.action === "refuse") root.promptError = d.reason
                    else if (d.action === "image") { root.prompt = ""; editor.focusText(); editor.addPaths([p]) }
                    else if (Note.openNeedsConfirm(editor.empty, NotepadState.savedSinceEdit)) {
                        root.prompt = "replace"
                        root.promptError = "Replace the note with " + Note.baseName(p) + "? The note is not saved to a file."
                        confirmBtn.forceActiveFocus()
                    } else root.readFile(p)
                }
            }
        }
    }

    function confirmPrompt() {
        if (root.prompt === "overwrite") root.writeFile(root.pendingPath, "replace")
        else if (root.prompt === "replace") root.readFile(root.pendingPath)
    }

    // ── Save: plain text, or a page with the pictures in it ──────────────────
    // The helper writes it (src/scripts/notepad.sh): the pictures' base64 is
    // made there, never in this process, and a new file is created
    // exclusively, so one that appeared since the question is not replaced.
    function writeFile(p, mode) {
        root.sync()
        const m = editor.model()
        const f = Note.saveFormat(p, m)
        saveProc.target = p
        saveProc.mode = mode
        saveProc.format = f.format
        saveProc.dropsPictures = f.dropsPictures
        saveProc.pictures = m.objects.filter(function (o) { return o.type === "image" }).length
        saveProc.everything = Note.savedEverything(m, f.format)
        saveProc.payload = f.format === "page" ? Note.pageSkeleton(m) : Note.exportText(m)
        saveProc.command = f.format === "page"
            ? ["bash", NotepadState.helper, "save-html", NotepadState.imageDir, p, mode]
            : ["bash", NotepadState.helper, "save-text", p, mode]
        saveProc.running = true
        savingTimer.restart()
    }
    Timer { id: savingTimer; interval: 200; onTriggered: if (saveProc.running) root.say("Saving…") }
    Process {
        id: saveProc
        property string target: ""
        property string mode: ""
        property string format: ""
        property bool dropsPictures: false
        property int pictures: 0
        property bool everything: false
        property string payload: ""
        stdinEnabled: true
        onStarted: {
            saveProc.write(saveProc.payload)
            saveProc.stdinEnabled = false
        }
        onExited: { saveProc.payload = ""; saveProc.stdinEnabled = true; savingTimer.stop() }
        stdout: StdioCollector {
            onStreamFinished: {
                const r = Note.parseSaved(String(this.text))
                const where = Note.shortPath(saveProc.target, root.home)
                if (r.exists) {
                    root.prompt = "overwrite"
                    root.promptError = Note.baseName(saveProc.target) + " already exists. Replace it?"
                    confirmBtn.forceActiveFocus()
                    return
                }
                if (!r.ok) {
                    if (root.prompt === "overwrite") root.prompt = "save"
                    root.promptError = "Could not save: " + r.reason
                    return
                }
                root.lastPath = saveProc.target
                root.prompt = ""
                NotepadState.savedSinceEdit = saveProc.everything
                editor.focusText()
                if (saveProc.dropsPictures)
                    root.say("Saved to " + where + " as text. Pictures were left out; save as .html to keep them.")
                else if (saveProc.format === "page" && saveProc.pictures > 0)
                    root.say("Saved to " + where + " with " + saveProc.pictures + (saveProc.pictures === 1 ? " picture." : " pictures."))
                else root.say("Saved to " + where)
            }
        }
    }

    // ── Open: a text file, or a saved page with its pictures ─────────────────
    function readFile(p) {
        root.pendingPath = p
        if (Note.openDecision(p, root.pendingProbe || Note.parseProbe("")).action === "page") {
            importProc.target = p
            importProc.command = ["bash", NotepadState.helper, "import-html", NotepadState.imageDir, p,
                                  String(Note.IMAGE_CAP), String(Note.IMPORT_CAP), String(Note.PAGE_TEXT_CAP),
                                  String(Note.PICTURE_CAP)]
            importProc.running = true
            return
        }
        root._readText(p)
    }
    function _readText(p) {
        const d = Note.openDecision(p, root.pendingProbe || Note.parseProbe(""), true)
        if (d.action === "refuse") { root.prompt = "open"; root.promptError = d.reason; return }
        openFile.target = p
        if (openFile.path === p) openFile.reload()
        else openFile.path = p
    }
    function _opened(p, pictures) {
        root.sync()
        NotepadState.commitNote(editor.model())
        NotepadState.savedSinceEdit = true
        root.lastPath = p
        root.prompt = ""
        editor.focusText()
        root.say("Opened " + Note.shortPath(p, root.home)
                 + (pictures > 0 ? " with " + pictures + (pictures === 1 ? " picture" : " pictures") : "")
                 + ". Ctrl+Z puts the old note back.")
    }
    Process {
        id: importProc
        property string target: ""
        stdout: StdioCollector {
            onStreamFinished: {
                const p = importProc.target
                const r = Note.parseImport(String(this.text), p)
                if (r.kind === "page") {
                    // The pictures go in first, so the editor finds them.
                    stageProc.model = r.model
                    stageProc.target = p
                    stageProc.command = ["bash", NotepadState.helper, "import-commit", NotepadState.imageDir, r.stage]
                    stageProc.running = true
                    return
                }
                // Not taken: nothing it staged is kept.
                if (r.stage !== "")
                    Quickshell.execDetached(["bash", NotepadState.helper, "import-drop", NotepadState.imageDir, r.stage])
                if (r.kind === "text") {
                    root._readText(p)
                } else {
                    root.prompt = "open"
                    root.promptError = r.reason
                }
            }
        }
    }
    Process {
        id: stageProc
        property var model: null
        property string target: ""
        stdout: StdioCollector {
            onStreamFinished: {
                if (String(this.text).indexOf("ok") !== 0) {
                    root.prompt = "open"
                    root.promptError = "The pictures in " + Note.baseName(stageProc.target) + " could not be stored."
                    return
                }
                editor.replaceModel(stageProc.model)
                root._opened(stageProc.target, Note.pictureCount(stageProc.model))
            }
        }
    }
    FileView {
        id: openFile
        property string target: ""
        watchChanges: false
        printErrors: false
        onLoaded: {
            if (openFile.target === "") return
            editor.replaceText(openFile.text())
            root._opened(openFile.target, 0)
            openFile.target = ""
        }
        onLoadFailed: function (error) {
            if (openFile.target === "") return
            root.prompt = "open"
            root.promptError = "Could not open: " + FileViewError.toString(error)
            openFile.target = ""
        }
    }

    function copy() { editor.copy() }
    function clear() {
        if (editor.empty) return
        editor.clearAll()
        root.say("Cleared", true)
        editor.focusText()
    }
    function dismiss() {
        if (root.prompt !== "") root.cancelPrompt()
        else root.closePad()
    }
    function closePad() {
        root.sync()
        NotepadState.close()
    }

    // ── Stored pictures nothing refers to ────────────────────────────────────
    // Deleted here, when the window is built (the first open after the shell
    // starts) and never later. While the editor lives, undo can bring a
    // deleted picture back, so its file must still be there.
    // Only after a clean read of the note (Note.gcAllowed), against every
    // object the editor knows, and never a file newer than the listing: a
    // picture stored while it was read belongs to a paste still arriving.
    Process {
        id: gcList
        property real since: 0
        command: ["bash", NotepadState.helper, "list", NotepadState.imageDir]
        stdout: StdioCollector {
            onStreamFinished: {
                const known = Object.keys(editor.registry).map(function (k) { return editor.registry[k] })
                const v = Note.gcVictims(Note.parseListing(String(this.text)), known, gcList.since)
                if (v.length > 0)
                    Quickshell.execDetached(["bash", NotepadState.helper, "remove", NotepadState.imageDir].concat(v))
            }
        }
    }

    // The note goes into the editor once NotepadState has read it.
    property bool _started: false
    function _start() {
        if (root._started || !NotepadState.ready) return
        root._started = true
        editor.loadModel(NotepadState.note)
        root.place()
        root._takeFocus()
        if (Note.gcAllowed(NotepadState.loadState, NotepadState.unreadableCopies, NotepadState.loadClean)) {
            gcList.since = Math.floor(Date.now() / 1000)
            gcList.running = true
        }
    }
    Connections {
        target: NotepadState
        function onReadyChanged() { root._start() }
    }

    Component.onCompleted: {
        NotepadState.pendingOwner = root
        root.place()
        root._start()
        root._takeFocus()
    }

    // ── The pad ──────────────────────────────────────────────────────────────
    Elevation { target: card; level: "popup" }

    Rectangle {
        id: card
        x: root.padX - (root.full ? 0 : root.restX)
        y: root.padY - (root.full ? 0 : root.restY)
        width: root.padW
        height: root.padH
        // The new top bars' panels have rounder corners and a fainter rim.
        radius: SettingsService.newBar ? theme.px(24) : theme.radiusL
        color: Theme.background
        border.color: NotepadState.holding ? Theme.outlineStrong : SettingsService.newBar ? Theme.surfaceSelected : Theme.outlineSoft
        border.width: 1
        opacity: life.content * life.alpha
        scale: life.cardScale()
        Accessible.role: Accessible.Dialog
        Accessible.name: "Notepad"

        // Escape anywhere in the pad: a prompt closes first, then the pad.
        Keys.onEscapePressed: root.dismiss()

        // ── Header: drag here ────────────────────────────────────────────────
        Item {
            id: header
            anchors { top: parent.top; left: parent.left; right: parent.right }
            height: theme.controlProminent + theme.spaceS

            // Only while holding: the window is the whole output then, so a
            // point in it is a point on the output.
            MouseArea {
                id: dragArea
                anchors.fill: parent
                enabled: root.grabbing
                cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                property point start
                property point origin
                onPressed: function (m) {
                    start = mapToItem(root.contentItem, m.x, m.y)
                    origin = Qt.point(root.padX, root.padY)
                }
                onPositionChanged: function (m) {
                    const p = mapToItem(root.contentItem, m.x, m.y)
                    root.moveTo(origin.x + p.x - start.x, origin.y + p.y - start.y)
                }
                onReleased: root.remember()
            }

            Text {
                anchors { left: parent.left; leftMargin: theme.spaceL; verticalCenter: parent.verticalCenter }
                text: "Notepad"
                font.family: Theme.fontUi
                font.pixelSize: theme.typeHeading
                font.weight: Font.DemiBold
                color: Theme.textPrimary
            }

            Row {
                anchors { right: parent.right; rightMargin: theme.spaceS; verticalCenter: parent.verticalCenter }
                spacing: theme.spaceXS

                CfgButton { id: openBtn; label: "Open";  Accessible.name: "Open file";    anchors.verticalCenter: parent.verticalCenter; enabled: NotepadState.ready; onClicked: root.askOpen() }
                CfgButton { label: "Save";  Accessible.name: "Save to file"; anchors.verticalCenter: parent.verticalCenter; onClicked: root.askSave() }
                CfgButton { label: "Copy";  Accessible.name: editor.hasSelection ? "Copy selection" : "Copy note"; anchors.verticalCenter: parent.verticalCenter; onClicked: root.copy() }
                CfgButton { label: "Clear"; Accessible.name: "Clear note";   anchors.verticalCenter: parent.verticalCenter; enabled: !editor.empty && NotepadState.ready; onClicked: root.clear() }
                Item { width: theme.spaceXS; height: 1 }
                RimeIconButton {
                    glyph: "󰛖"
                    label: "Monospace font"
                    selected: NotepadState.view.mono
                    Accessible.checkable: true
                    Accessible.checked: NotepadState.view.mono
                    onActivated: NotepadState.setView({ mono: !NotepadState.view.mono })
                }
                RimeIconButton {
                    glyph: "󰖶"
                    label: "Wrap lines"
                    selected: NotepadState.view.wrap
                    Accessible.checkable: true
                    Accessible.checked: NotepadState.view.wrap
                    onActivated: NotepadState.setView({ wrap: !NotepadState.view.wrap })
                }
                RimeIconButton {
                    glyph: "󰅖"
                    label: "Close notepad"
                    onActivated: root.closePad()
                }
            }
        }

        // ── Prompt: a path, or a question ────────────────────────────────────
        Rectangle {
            id: promptBar
            anchors { top: header.bottom; left: parent.left; right: parent.right; leftMargin: theme.spaceS; rightMargin: theme.spaceS }
            visible: root.prompt !== ""
            height: visible ? promptCol.implicitHeight + 2 * theme.spaceS : 0
            radius: theme.radiusM
            color: Theme.surfaceRaised

            Column {
                id: promptCol
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: theme.spaceS }
                spacing: theme.spaceS

                Row {
                    width: parent.width
                    spacing: theme.spaceS
                    visible: root.prompt === "save" || root.prompt === "open"

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.prompt === "save" ? "Save as" : "Open"
                        font.family: Theme.fontUi
                        font.pixelSize: theme.typeBodySmall
                        color: Theme.textSecondary
                    }
                    Rectangle {
                        width: parent.width - x - pathGo.width - pathCancel.width - 2 * parent.spacing
                        height: theme.controlStandard
                        radius: theme.radiusS
                        color: Theme.surfaceHigh
                        border.width: 1
                        border.color: field.activeFocus ? Theme.accentText : Theme.outlineSoft
                        TextInput {
                            id: field
                            objectName: "notepadPath"
                            anchors.fill: parent
                            anchors.leftMargin: theme.spaceS
                            anchors.rightMargin: theme.spaceS
                            verticalAlignment: TextInput.AlignVCenter
                            font.family: Theme.fontMono
                            font.pixelSize: theme.typeMono
                            color: Theme.textPrimary
                            selectionColor: Theme.accentContainer
                            selectedTextColor: Theme.textOnAccentContainer
                            selectByMouse: true
                            clip: true
                            activeFocusOnTab: true
                            Accessible.role: Accessible.EditableText
                            Accessible.name: root.prompt === "save" ? "File to save to" : "File to open"
                            onTextEdited: root.promptError = ""
                            onAccepted: root.commitPrompt()
                            Keys.onEscapePressed: root.cancelPrompt()
                        }
                    }
                    CfgButton { id: pathGo; label: root.prompt === "save" ? "Save" : "Open"; variant: "accent"; anchors.verticalCenter: parent.verticalCenter; onClicked: root.commitPrompt() }
                    CfgButton { id: pathCancel; label: "Cancel"; anchors.verticalCenter: parent.verticalCenter; onClicked: root.cancelPrompt() }
                }

                // What is in the folder the path names, filtered by the name
                // typed so far. A folder opens; a file fills the path.
                ListView {
                    id: listing
                    width: parent.width
                    visible: (root.prompt === "save" || root.prompt === "open") && count > 0
                    height: visible ? Math.min(contentHeight, theme.rowHeight * 4) : 0
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    readonly property string dirPath: {
                        const p = Note.resolvePath(field.text, root.home, root.documents || root.home)
                        return field.text.endsWith("/") ? p : Note.dirName(p)
                    }
                    readonly property string prefix: field.text.endsWith("/") ? "" : Note.baseName(field.text).toLowerCase()
                    model: FolderListModel {
                        folder: root.prompt === "save" || root.prompt === "open" ? Note.fileUrl(listing.dirPath) : ""
                        showDirsFirst: true
                        showHidden: false
                        showDotAndDotDot: false
                        sortCaseSensitive: false
                    }
                    delegate: RimePressable {
                        id: row
                        required property string fileName
                        required property string filePath
                        required property bool fileIsDir
                        readonly property bool match: listing.prefix === "" || fileName.toLowerCase().indexOf(listing.prefix) === 0
                        width: listing.width
                        height: match ? theme.controlStandard : 0
                        visible: match
                        radius: theme.radiusS
                        Accessible.name: (fileIsDir ? "Folder " : "File ") + fileName
                        onActivated: {
                            field.text = Note.shortPath(filePath, root.home) + (fileIsDir ? "/" : "")
                            field.forceActiveFocus()
                            field.cursorPosition = field.text.length
                            if (!fileIsDir && root.prompt === "open") root.commitPrompt()
                        }
                        Rectangle { anchors.fill: parent; radius: row.radius; color: row.stateLayer() }
                        Text {
                            anchors { left: parent.left; leftMargin: theme.spaceS; right: parent.right; rightMargin: theme.spaceS; verticalCenter: parent.verticalCenter }
                            text: (row.fileIsDir ? "󰉋  " : "󰈔  ") + row.fileName
                            textFormat: Text.PlainText
                            elide: Text.ElideMiddle
                            font.family: Theme.fontUi
                            font.pixelSize: theme.typeBodySmall
                            color: row.fileIsDir ? Theme.textPrimary : Theme.textSecondary
                        }
                        RimeFocusRing { target: row }
                    }
                }

                Row {
                    width: parent.width
                    spacing: theme.spaceS
                    visible: root.promptError !== ""
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - (confirmRow.visible ? confirmRow.width + parent.spacing : 0)
                        text: root.promptError
                        textFormat: Text.PlainText
                        wrapMode: Text.WordWrap
                        font.family: Theme.fontUi
                        font.pixelSize: theme.typeBodySmall
                        color: root.prompt === "overwrite" || root.prompt === "replace" ? Theme.textPrimary : Theme.danger
                    }
                    Row {
                        id: confirmRow
                        visible: root.prompt === "overwrite" || root.prompt === "replace"
                        spacing: theme.spaceS
                        anchors.verticalCenter: parent.verticalCenter
                        CfgButton { id: confirmBtn; label: "Replace"; variant: "danger"; onClicked: root.confirmPrompt() }
                        CfgButton { label: "Cancel"; onClicked: root.cancelPrompt() }
                    }
                }
            }
        }

        // ── What is wrong with the saved note, until it is put right ─────────
        Rectangle {
            id: noticeBar
            // Delete was pressed once: the bar asks before anything goes.
            property bool confirmDiscard: false
            onKindChanged: noticeBar.confirmDiscard = false
            // loading | error | newer | unsaved | kept | ""
            readonly property string kind: NotepadState.loadState === "loading" ? "loading"
                : NotepadState.loadState === "error" ? "error"
                : NotepadState.loadState === "newer" ? "newer"
                : NotepadState.saveError !== "" ? "unsaved"
                : NotepadState.ready && NotepadState.unreadableCopies > 0 ? "kept"
                : ""
            readonly property string text: kind === "loading" ? "Reading the saved note…"
                : kind === "error"
                    ? "The saved note could not be read (" + NotepadState.loadError + "). Nothing is saved until it can be."
                : kind === "newer" ? NotepadState.loadError + "."
                : kind === "unsaved" ? "Not saved: " + NotepadState.saveError + ". Trying again."
                : kind === "kept" && noticeBar.confirmDiscard ? Note.discardQuestion(NotepadState.unreadableCopies)
                : kind === "kept" ? Note.keptNotice(NotepadState.unreadableCopies, NotepadState.keptWhy, NotepadState.keptPictures)
                : ""
            anchors { top: promptBar.bottom; topMargin: visible ? theme.spaceS : 0
                      left: parent.left; right: parent.right; leftMargin: theme.spaceS; rightMargin: theme.spaceS }
            visible: noticeBar.text !== ""
            height: visible ? Math.max(noticeText.implicitHeight, noticeButtons.height) + 2 * theme.spaceS : 0
            radius: theme.radiusM
            color: Theme.surfaceRaised
            Text {
                id: noticeText
                objectName: "notepadNotice"
                anchors { left: parent.left; right: noticeButtons.left
                          verticalCenter: parent.verticalCenter; margins: theme.spaceS }
                text: noticeBar.text
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
                font.family: Theme.fontUi
                font.pixelSize: theme.typeBodySmall
                color: noticeBar.kind === "loading" || noticeBar.kind === "kept" ? Theme.textSecondary : Theme.danger
                Accessible.role: Accessible.AlertMessage
                Accessible.name: noticeBar.text
            }
            Row {
                id: noticeButtons
                anchors { right: parent.right; rightMargin: theme.spaceS; verticalCenter: parent.verticalCenter }
                spacing: theme.spaceS
                CfgButton {
                    visible: noticeBar.kind === "error"
                    label: "Try again"
                    onClicked: NotepadState.load()
                }
                CfgButton {
                    visible: noticeBar.kind === "kept" && !noticeBar.confirmDiscard
                    label: "Show folder"
                    onClicked: NotepadState.showKept()
                }
                CfgButton {
                    objectName: "notepadDiscardKept"
                    visible: noticeBar.kind === "kept" && !noticeBar.confirmDiscard
                    label: Note.discardLabel(NotepadState.unreadableCopies)
                    onClicked: noticeBar.confirmDiscard = true
                }
                CfgButton {
                    objectName: "notepadDiscardConfirm"
                    visible: noticeBar.kind === "kept" && noticeBar.confirmDiscard
                    label: "Delete"
                    onClicked: { noticeBar.confirmDiscard = false; NotepadState.discardKept() }
                }
                CfgButton {
                    visible: noticeBar.kind === "kept" && noticeBar.confirmDiscard
                    label: "Cancel"
                    onClicked: noticeBar.confirmDiscard = false
                }
            }
        }

        // ── The text ─────────────────────────────────────────────────────────
        NotepadEditor {
            id: editor
            theme: root.theme
            readOnly: !NotepadState.ready
            anchors { top: noticeBar.bottom; topMargin: root.prompt !== "" || noticeBar.visible ? theme.spaceS : 0
                      left: parent.left; right: parent.right; bottom: footer.top
                      leftMargin: theme.spaceL; rightMargin: theme.spaceS }
            mono: NotepadState.view.mono
            wrap: NotepadState.view.wrap
            imageDir: NotepadState.imageDir
            helper: NotepadState.helper
            onEdited: { if (!syncTimer.running) syncTimer.start(); NotepadState.savedSinceEdit = false }
            onNotice: function (text) { root.say(text) }
            onSaveRequested: root.askSave()
            onOpenRequested: root.askOpen()
            onCloseRequested: root.dismiss()
            onToolbarRequested: openBtn.forceActiveFocus()
        }

        // ── Footer: counts and what just happened ────────────────────────────
        Item {
            id: footer
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom
                      leftMargin: theme.spaceL; rightMargin: theme.spaceL }
            height: theme.controlStandard + theme.spaceXS
            readonly property var c: Note.counts(NotepadState.note)

            Text {
                id: countText
                anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                text: footer.c.lines + (footer.c.lines === 1 ? " line" : " lines") + " · "
                      + footer.c.chars + (footer.c.chars === 1 ? " character" : " characters")
                font.family: Theme.fontUi
                font.pixelSize: theme.typeCaption
                color: Theme.textTertiary
            }
            Row {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: theme.spaceS
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, footer.width - countText.width - theme.spaceL - (undoBtn.visible ? undoBtn.width + theme.spaceS : 0))
                    text: root.status
                    textFormat: Text.PlainText
                    elide: Text.ElideLeft
                    font.family: Theme.fontUi
                    font.pixelSize: theme.typeCaption
                    color: Theme.textSecondary
                    Accessible.role: Accessible.StaticText
                    Accessible.name: root.status
                }
                CfgButton {
                    id: undoBtn
                    visible: root.offerUndo
                    label: "Undo clear"
                    anchors.verticalCenter: parent.verticalCenter
                    onClicked: { editor.undo(); root.say(""); editor.focusText() }
                }
            }
        }

        // ── Resize grips: every edge and corner ──────────────────────────────
        Repeater {
            model: [
                { l: 1, r: 0, t: 0, b: 0, c: Qt.SizeHorCursor },  { l: 0, r: 1, t: 0, b: 0, c: Qt.SizeHorCursor },
                { l: 0, r: 0, t: 1, b: 0, c: Qt.SizeVerCursor },  { l: 0, r: 0, t: 0, b: 1, c: Qt.SizeVerCursor },
                { l: 1, r: 0, t: 1, b: 0, c: Qt.SizeFDiagCursor }, { l: 0, r: 1, t: 0, b: 1, c: Qt.SizeFDiagCursor },
                { l: 0, r: 1, t: 1, b: 0, c: Qt.SizeBDiagCursor }, { l: 1, r: 0, t: 0, b: 1, c: Qt.SizeBDiagCursor }
            ]
            delegate: MouseArea {
                id: grip
                required property var modelData
                readonly property int edge: theme.px(6)
                readonly property int corner: theme.px(14)
                readonly property bool isCorner: (modelData.l || modelData.r) && (modelData.t || modelData.b)
                x: modelData.r ? card.width - (isCorner ? corner : edge) : (modelData.l ? 0 : corner)
                y: modelData.b ? card.height - (isCorner ? corner : edge) : (modelData.t ? 0 : corner)
                width: isCorner ? corner : (modelData.l || modelData.r ? edge : card.width - 2 * corner)
                height: isCorner ? corner : (modelData.t || modelData.b ? edge : card.height - 2 * corner)
                z: 10
                enabled: root.grabbing
                cursorShape: modelData.c
                property point start
                property var origin
                onPressed: function (m) {
                    start = mapToItem(root.contentItem, m.x, m.y)
                    origin = { x: root.padX, y: root.padY, w: root.padW, h: root.padH }
                }
                onPositionChanged: function (m) {
                    const p = mapToItem(root.contentItem, m.x, m.y)
                    const r = Note.resizeRect(origin, modelData, p.x - start.x, p.y - start.y,
                                              { w: root.areaW, h: root.areaH }, root.minSize)
                    root.padX = r.x; root.padY = r.y; root.padW = r.w; root.padH = r.h
                }
                onReleased: root.remember()
            }
        }

        // Resting, a press anywhere on the pad gives it the keyboard back, and
        // does only that: the window grows to the whole output under the
        // pointer, so a click or a drag begun now would land elsewhere.
        //
        // With SUPER held the pad is carried instead. The window grows first,
        // and where the pointer is counts from the output's corner only once
        // that is on screen (`grown`). The keys come back at the end: Hyprland
        // ends a press when its surface takes the keyboard.
        SuperDrag {
            id: superDrag
            anchors.fill: parent
            z: 20
            ground: root.contentItem
            enabled: NotepadState.open
            acceptedButtons: Qt.AllButtons
            property bool carrying: false
            property bool grown: false
            ready: !carrying || grown
            onPressed: function (m) {
                if (NotepadState.holding) return
                if (held) { grown = false; carrying = true; growing.restart() }
                else NotepadState.hold()
                m.accepted = true
            }
            // Where nobody said that SUPER was down (takeSuperPress is
            // Hyprland's), the press gave a resting pad the keys, and with them
            // it hears of SUPER now.
            onPositionChanged: function (m) {
                if (!held && (m.modifiers & Qt.MetaModifier) && (m.buttons & Qt.LeftButton)) {
                    held = true; grown = false; carrying = true; growing.restart()
                }
            }
            // Put down, it takes the keys, unless something else took them on
            // the way. Cut short (a fullscreen window covered it), it rests.
            onReleased: {
                growing.stop()
                if (carrying && !Popups.anyOpen && !NexusState.open) NotepadState.hold()
                carrying = false
            }
            onCanceled: { growing.stop(); carrying = false }
            onMoved: (x, y) => root.moveTo(x, y)
            onDropped: root.remember()
        }
        Connections {
            target: root
            function onWidthChanged() { if (superDrag.carrying && !superDrag.grown) growing.restart() }
        }
        Timer {
            id: growing
            interval: 50
            onTriggered: superDrag.grown = root.width >= root.areaW
        }
    }
}
