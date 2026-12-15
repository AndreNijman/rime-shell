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
// tile on the Dashboard's Home. Dragged by its header, resized from any edge
// or corner; its place, its size and its text survive closing it, a shell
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
// RESTING: after that click the pad stays where it is, takes no keys, and its
// input region is the pad alone, so everything around it is the desktop
// again. A click on the pad, or the shortcut, gives it the keys back. This is
// also the state files can be dragged into it in: while the pad holds the
// pointer, no drag from another window can start.
//
// Escape, the close button and the shortcut while holding close it. Closing
// keeps the text; it is written to disk as it closes.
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
    visible: life.mapped

    anchors.top: true
    anchors.left: true
    anchors.right: true
    anchors.bottom: true
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "rime-notepad"

    // Holding the keyboard (see the header). One condition for the grab, the
    // input region and the catcher, so they cannot disagree.
    readonly property bool grabbing: NotepadState.open && NotepadState.holding
    WlrLayershell.keyboardFocus: root.grabbing ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    MouseArea {
        id: outside
        anchors.fill: parent
        enabled: root.grabbing
        acceptedButtons: Qt.AllButtons
        onClicked: NotepadState.release()
    }

    // Holding: the whole window. Resting: the pad. Closing: nothing, so a pad
    // fading out does not eat the click that follows it.
    mask: Region { item: root.grabbing ? outside : (life.open ? card : null) }

    // Another surface that takes the keyboard gets it: the pad lets go.
    Connections {
        target: Popups
        function onAnyOpenChanged() { if (Popups.anyOpen) NotepadState.release() }
    }
    Connections {
        target: NexusState
        function onOpenChanged() { if (NexusState.open) NotepadState.release() }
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

    function place() {
        if (root.width < 2 || root.height < 2) return
        const r = Note.clampRect(NotepadState.view, { w: root.width, h: root.height }, root.minSize, root.edgeMargin)
        card.x = r.x; card.y = r.y; card.width = r.w; card.height = r.h
    }
    function remember() {
        NotepadState.setView({ x: Math.round(card.x), y: Math.round(card.y),
                               w: Math.round(card.width), h: Math.round(card.height) })
    }
    // A monitor change (a different resolution, a different output) puts it
    // back on screen.
    onWidthChanged: if (life.open) root.place()
    onHeightChanged: if (life.open) root.place()

    // ── The note, kept in step with NotepadState ─────────────────────────────
    // At most 250 ms behind the editor, then written at once (NotepadState):
    // a shell killed half a second after a keystroke still has it.
    Timer {
        id: syncTimer
        interval: 250
        onTriggered: NotepadState.commitNote(editor.model())
    }
    function sync() {
        if (!syncTimer.running) return
        syncTimer.stop()
        NotepadState.commitNote(editor.model())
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
        field.text = Note.shortPath(root.lastPath !== "" ? root.lastPath
                                    : root._docs() + "/" + Note.defaultFileName(new Date()), root.home)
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
        const p = root._fieldPath()
        if (p === "") { root.promptError = "Type a file name."; return }
        root.pendingPath = p
        probe.mode = root.prompt
        probe.command = ["bash", NotepadState.helper, "probe", p]
        probe.running = true
    }

    Process {
        id: probe
        property string mode: ""
        stdout: StdioCollector {
            onStreamFinished: {
                const pr = Note.parseProbe(String(this.text))
                const p = root.pendingPath
                if (probe.mode === "save") {
                    const d = Note.saveDecision(p, pr)
                    if (d.action === "refuse") root.promptError = d.reason
                    else if (d.action === "confirm") { root.prompt = "overwrite"; root.promptError = d.reason; confirmBtn.forceActiveFocus() }
                    else root.writeFile(p)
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
        if (root.prompt === "overwrite") root.writeFile(root.pendingPath)
        else if (root.prompt === "replace") root.readFile(root.pendingPath)
    }

    function writeFile(p) {
        root.sync()
        const m = editor.model()
        saveFile.target = p
        saveFile.pictures = m.objects.some(function (o) { return o.type === "image" })
        saveFile.path = p
        saveFile.setText(Note.exportText(m))
    }
    FileView {
        id: saveFile
        property string target: ""
        property bool pictures: false
        preload: false
        atomicWrites: true
        watchChanges: false
        printErrors: false
        onSaved: {
            root.lastPath = saveFile.target
            root.prompt = ""
            NotepadState.savedSinceEdit = true
            editor.focusText()
            root.say("Saved to " + Note.shortPath(saveFile.target, root.home)
                     + (saveFile.pictures ? ". Pictures are not included." : ""))
        }
        onSaveFailed: function (error) {
            if (root.prompt === "overwrite") root.prompt = "save"
            root.promptError = "Could not save: " + error
        }
    }

    function readFile(p) {
        openFile.target = p
        if (openFile.path === p) openFile.reload()
        else openFile.path = p
    }
    FileView {
        id: openFile
        property string target: ""
        watchChanges: false
        printErrors: false
        onLoaded: {
            if (openFile.target === "") return
            editor.replaceText(openFile.text())
            root.sync()
            NotepadState.commitNote(editor.model())
            NotepadState.savedSinceEdit = true
            root.lastPath = openFile.target
            root.prompt = ""
            editor.focusText()
            root.say("Opened " + Note.shortPath(openFile.target, root.home) + ". Ctrl+Z puts the old note back.")
            openFile.target = ""
        }
        onLoadFailed: function (error) {
            if (openFile.target === "") return
            root.prompt = "open"
            root.promptError = "Could not open: " + error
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
    Process {
        id: gcList
        command: ["bash", NotepadState.helper, "list", NotepadState.imageDir]
        stdout: StdioCollector {
            onStreamFinished: {
                const v = Note.gcVictims(String(this.text).split("\n"), NotepadState.note.objects)
                if (v.length > 0)
                    Quickshell.execDetached(["bash", NotepadState.helper, "remove", NotepadState.imageDir].concat(v))
            }
        }
    }

    Component.onCompleted: {
        editor.loadModel(NotepadState.note)
        gcList.running = true
        root.place()
        root._takeFocus()
    }

    // ── The pad ──────────────────────────────────────────────────────────────
    Elevation { target: card; level: "popup" }

    Rectangle {
        id: card
        width: root.minSize.w; height: root.minSize.h
        radius: theme.radiusL
        color: Theme.background
        border.color: NotepadState.holding ? Theme.outlineStrong : Theme.outlineSoft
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

            MouseArea {
                id: dragArea
                anchors.fill: parent
                cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                property point start
                property point origin
                onPressed: function (m) {
                    NotepadState.hold()
                    start = mapToItem(root.contentItem, m.x, m.y)
                    origin = Qt.point(card.x, card.y)
                }
                onPositionChanged: function (m) {
                    const p = mapToItem(root.contentItem, m.x, m.y)
                    card.x = Math.max(0, Math.min(root.width - card.width, origin.x + p.x - start.x))
                    card.y = Math.max(0, Math.min(root.height - card.height, origin.y + p.y - start.y))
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

                CfgButton { id: openBtn; label: "Open";  Accessible.name: "Open file";    anchors.verticalCenter: parent.verticalCenter; onClicked: root.askOpen() }
                CfgButton { label: "Save";  Accessible.name: "Save to file"; anchors.verticalCenter: parent.verticalCenter; onClicked: root.askSave() }
                CfgButton { label: "Copy";  Accessible.name: editor.hasSelection ? "Copy selection" : "Copy note"; anchors.verticalCenter: parent.verticalCenter; onClicked: root.copy() }
                CfgButton { label: "Clear"; Accessible.name: "Clear note";   anchors.verticalCenter: parent.verticalCenter; enabled: !editor.empty; onClicked: root.clear() }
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

        // ── The text ─────────────────────────────────────────────────────────
        NotepadEditor {
            id: editor
            theme: root.theme
            anchors { top: promptBar.bottom; topMargin: root.prompt !== "" ? theme.spaceS : 0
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
                cursorShape: modelData.c
                property point start
                property var origin
                onPressed: function (m) {
                    NotepadState.hold()
                    start = mapToItem(root.contentItem, m.x, m.y)
                    origin = { x: card.x, y: card.y, w: card.width, h: card.height }
                }
                onPositionChanged: function (m) {
                    const p = mapToItem(root.contentItem, m.x, m.y)
                    const r = Note.resizeRect(origin, modelData, p.x - start.x, p.y - start.y,
                                              { w: root.width, h: root.height }, root.minSize)
                    card.x = r.x; card.y = r.y; card.width = r.w; card.height = r.h
                }
                onReleased: root.remember()
            }
        }

        // Resting, a press anywhere on the pad gives it the keyboard back, and
        // the press goes on to whatever is under it.
        MouseArea {
            anchors.fill: parent
            z: 20
            enabled: NotepadState.open && !NotepadState.holding
            acceptedButtons: Qt.AllButtons
            onPressed: function (m) { NotepadState.hold(); m.accepted = false }
        }
    }
}
