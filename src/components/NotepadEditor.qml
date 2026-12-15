import QtQuick
import Quickshell
import Quickshell.Io
import "../"
import "controls"
import "../services/notepad.js" as Note

// ─────────────────────────────────────────────────────────────────────────────
// NotepadEditor — the notepad's text, with pictures and files inline
// (windows/Notepad.qml is the window around it; services/notepad.js holds
// every decision that can be made without Qt).
//
// ── How a picture sits in the text ──────────────────────────────────────────
//
// A rich-text TextEdit can hold an image inline, and its undo, selection,
// Backspace and Delete then treat it as one character. What it cannot do is
// decode one off the GUI thread: an <img> of a 12-megapixel photo held the
// window for 353 ms (measured, offscreen, Qt 6). So the TextEdit holds a
// PLACEHOLDER of the right size — a 1×1 transparent PNG whose source carries
// the object's id, `notepad-slot.png?o=<id>` — and the picture itself is an
// Image item laid over that placeholder, decoded asynchronously and no larger
// than it is drawn. A file is the same: a placeholder in the text, and a chip
// over it that is a real button, with a name a screen reader reads and a
// click that opens the file.
//
// The overlays follow the text through positionToRectangle(). Which object is
// where is read back from the TextEdit's HTML (each placeholder's id is in its
// source) whenever the number of objects changes AND after every edit that can
// put one object where another was without changing the number: an insert
// over a selection (a picture pasted over a selected picture), any edit while
// a selection held an object (an input method committing over it), an Open,
// an undo or a redo (Note.needIds). Any other edit only moves them, which is
// a handful of rectangle lookups. A U+FFFC typed is refused at the key; one
// an input method commits is not a placeholder (its formatted text holds no
// <img>), so it is left out of the pairing and of the saved note
// (Note.fromEditor's `strays`) and stays in the editor as a plain character.
// It is not removed: a removal would be an undo step that undo brings back.
//
// ── What comes in from outside ──────────────────────────────────────────────
//
// Nothing foreign is ever handed to the TextEdit. Its own paste would take the
// clipboard's HTML, styling and all, so Ctrl+V and Shift+Insert are taken
// here and go through src/scripts/notepad.sh: files become pictures or chips,
// a picture is copied into the notepad's image directory, and text arrives as
// plain text and is escaped. A drop goes the same way. The middle button's
// primary-selection paste (Qt inserts that HTML too) is swallowed.
// ─────────────────────────────────────────────────────────────────────────────
Item {
    id: root

    required property ThemeSet theme
    property bool mono: false
    property bool wrap: true
    property string imageDir: ""
    property string helper: ""
    // Until the saved note is read (or when it could not be), nothing goes in.
    property bool readOnly: false

    readonly property alias textItem: te
    readonly property bool hasSelection: te.selectionEnd > te.selectionStart
    readonly property bool empty: te.length === 0

    signal edited()
    signal notice(string text)
    signal saveRequested()
    signal openRequested()
    signal closeRequested()
    signal toolbarRequested()

    function focusText() { te.forceActiveFocus() }
    function undo() { root._undo() }

    // ── The document ─────────────────────────────────────────────────────────
    // Every object ever placed in this editor, by id. Never shrinks while the
    // editor lives: undo can bring back an object that was deleted.
    property var registry: ({})
    property int _nextId: 1
    property int regTick: 0
    readonly property string _slot: Qt.resolvedUrl("../assets/notepad-slot.png")

    function _register(o) {
        const id = root._nextId++
        root.registry[id] = Object.assign({ missing: false }, o)
        return id
    }

    function _maxImageW() { return Math.max(theme.px(80), Math.min(te.width - theme.px(4), theme.px(720))) }
    function _maxChipW()  { return Math.max(theme.px(80), Math.min(te.width - theme.px(4), theme.px(300))) }
    readonly property int chipH: theme.px(26)

    function _chipW(name) {
        chipMetrics.text = name
        return Math.min(root._maxChipW(), Math.ceil(chipMetrics.width) + theme.px(12) + theme.px(18) + theme.px(6))
    }

    function _tag(id) {
        const o = root.registry[id]
        let w, h
        if (o.type === "image") {
            const d = Note.displaySize(o.w, o.h, root._maxImageW())
            w = d.w; h = d.h
        } else {
            w = root._chipW(o.name); h = root.chipH
        }
        return '<img src="' + root._slot + "?o=" + id + '" width="' + w + '" height="' + h + '" />'
    }

    // Replace everything with `model` (start-up, or after the window is
    // rebuilt). Not undoable, and not meant to be: there is nothing before it.
    // Loading is not an edit: it does not say `edited`, so nothing is written.
    function loadModel(model) {
        root.registry = ({})
        root._nextId = 1
        root._ids = []
        root._count = 0
        const fileIds = []
        root._loading = true
        te.text = Note.toHtml(model, function (o) {
            const id = root._register(o)
            if (o.type === "file") fileIds.push(id)
            return root._tag(id)
        })
        root._loading = false
        te.cursorPosition = te.length
        root._structural = true
        root._scan()
        root._checkFiles(fileIds)
    }
    property bool _loading: false

    // What the editor holds, as the saved model.
    function model() {
        root._scan()
        return Note.fromEditor(te.getText(0, te.length), root._ids, root.registry, root._strays)
    }

    // The selection (or everything) as a model, for Copy.
    function _rangeModel(a, b) {
        root._scan()
        const ids = []
        for (let i = 0; i < root._ids.length; i++) {
            const p = root.positions[root._ids[i]]
            if (p >= a && p < b) ids.push(root._ids[i])
        }
        // Stray object characters inside the range, by their ordinal in it.
        const strays = {}
        let k = 0
        for (let i = 0; i < root._objPos.length; i++) {
            const p = root._objPos[i]
            if (p < a || p >= b) continue
            if (root._strays[i]) strays[k] = true
            k++
        }
        return Note.fromEditor(te.getText(a, b), ids, root.registry, strays)
    }

    // ── Overlay bookkeeping ──────────────────────────────────────────────────
    property var _ids: []          // object ids in document order
    property int _count: 0
    property var positions: ({})   // id -> document position
    property var _objPos: []       // every U+FFFC's position, in order
    property var _strays: ({})     // ordinals among those that are not placeholders
    // A selection held an object: the next edit can swap it for something
    // else without changing the count (an input method's commit over it).
    property bool _selObj: false
    function _noteSelection() {
        const a = te.selectionStart, b = te.selectionEnd
        if (a >= b || root._selObj) return
        for (const id in root.positions)
            if (root.positions[id] >= a && root.positions[id] < b) { root._selObj = true; return }
    }
    property int layoutTick: 0

    // Set by every edit that can replace one object with another.
    property bool _structural: false

    function _scan() {
        // Nothing was ever placed: no overlay to move. (A stray U+FFFC in such
        // a note is dropped by fromEditor when it is saved.)
        if (root._nextId === 1 && !root._structural) return
        const s = te.getText(0, te.length)
        const pos = []
        for (let i = s.indexOf(Note.OBJ); i >= 0; i = s.indexOf(Note.OBJ, i + 1)) pos.push(i)
        if (Note.needIds(root._count, pos.length, root._structural)) {
            root._structural = false
            root._ids = Note.objectIds(te.text)
            root._count = pos.length
            // More object characters than placeholders: find which are not.
            const strays = {}
            if (root._ids.length < pos.length)
                for (let k = 0; k < pos.length; k++)
                    if (te.getFormattedText(pos[k], pos[k] + 1).indexOf("<img") < 0) strays[k] = true
            root._strays = strays
        }
        root._objPos = pos
        const m = {}
        let k = 0
        for (let j = 0; j < pos.length && k < root._ids.length; j++) {
            if (root._strays[j]) continue
            m[root._ids[k++]] = pos[j]
        }
        root.positions = m
        root.layoutTick++
    }
    function _rescan() { Qt.callLater(root._scan) }

    // Pictures in the note now, for the cap on adding one.
    function _imageCount() {
        let n = 0
        for (let i = 0; i < root._ids.length; i++) {
            const o = root.registry[root._ids[i]]
            if (o && o.type === "image") n++
        }
        return n
    }

    // ── Inserting ────────────────────────────────────────────────────────────
    function _insertHtml(html) {
        if (root.hasSelection) te.remove(te.selectionStart, te.selectionEnd)
        const at = te.cursorPosition
        const before = te.length
        te.insert(at, html)
        te.cursorPosition = Math.min(te.length, at + (te.length - before))
        root._structural = true
        root._scan()
    }

    function insertText(text) {
        if (root.readOnly) return
        const t = Note.cleanText(text)
        if (t === "") return
        root._insertHtml(Note.insertHtml(t))
    }

    function insertImage(file, w, h) {
        root._scan()
        const c = Note.pictureCapCheck(root._imageCount())
        if (!c.ok) { root.notice(c.reason); return }
        root._insertHtml(root._tag(root._register({ type: "image", file: file, w: Note.clampDim(w), h: Note.clampDim(h) })))
    }

    function insertFile(path) {
        root._insertHtml(root._tag(root._register({ type: "file", path: path, name: Note.baseName(path) })))
    }

    // Clear: one undoable step (the footer offers Undo; Ctrl+Z works too).
    function clearAll() {
        te.remove(0, te.length)
        root._scan()
    }

    // Open file: the note becomes the file's (text, or a saved page with its
    // pictures). ONE Ctrl+Z puts the old note back: TextEdit would record a
    // remove and an insert as two steps, and the first would leave (and save)
    // an empty note. So the text is replaced whole, which starts a new undo
    // history, and the note from before is kept here; Ctrl+Z with nothing
    // left to undo in TextEdit brings it back.
    property var _beforeReplace: null
    // The note an undo of an Open took away, for Redo. Any other edit after
    // that undo drops it, as an editor's redo does.
    property var _afterReplace: null
    property bool _replacing: false
    function replaceText(text) {
        root.replaceModel({ text: Note.cleanText(text), objects: [] })
    }
    function replaceModel(model) {
        root._beforeReplace = root.model()
        root._afterReplace = null
        root._setModel(model)
    }
    function _setModel(model) {
        const fileIds = []
        root._replacing = true
        te.text = Note.toHtml(model, function (o) {
            const id = root._register(o)
            if (o.type === "file") fileIds.push(id)
            return root._tag(id)
        })
        root._replacing = false
        te.cursorPosition = 0
        root._structural = true
        root._scan()
        root._checkFiles(fileIds)
    }
    // Undo, from the key or the footer's button.
    function _undo() {
        if (!te.canUndo && root._beforeReplace) {
            const m = root._beforeReplace
            root._beforeReplace = null
            root._afterReplace = root.model()
            root._setModel(m)
            te.cursorPosition = te.length
            return true
        }
        root._structural = true
        te.undo()
        return true
    }

    // Redo, from the key. Past an undone Open, puts the opened note back
    // (TextEdit's own history ended where the Open replaced the text).
    function _redo() {
        if (!te.canRedo && root._afterReplace) {
            const m = root._afterReplace
            root._afterReplace = null
            root._beforeReplace = root.model()
            root._setModel(m)
            te.cursorPosition = te.length
            return true
        }
        root._structural = true
        te.redo()
        return true
    }

    // ── Paths, pictures and files from outside ───────────────────────────────
    // One at a time, in order, so a drop of three files lands in the order it
    // was given whichever of them is a picture that has to be stored first.
    property var _queue: []
    property bool _busy: false

    function addPaths(paths) {
        if (root.readOnly) return
        for (let i = 0; i < paths.length; i++)
            root._queue.push({ kind: Note.isImageName(paths[i]) ? "image" : "file", path: paths[i] })
        root._next()
    }

    function _next() {
        if (root._busy) return
        const job = root._queue.shift()
        if (!job) return
        if (job.kind === "stored") {
            // A pasted picture, already stored: in line behind a drop that
            // is still being sized, never instead of it.
            root._busy = true
            root._stored(job.line)
            return
        }
        if (job.kind === "file") {
            root.insertFile(job.path)
            root._next()
            return
        }
        // A full note stores nothing more: checked before the copy, not after.
        root._scan()
        const c = Note.pictureCapCheck(root._imageCount())
        if (!c.ok) {
            root.notice(c.reason)
            root._next()
            return
        }
        root._busy = true
        storeProc.command = ["bash", root.helper, "store", root.imageDir, job.path, String(Note.IMAGE_CAP)]
        storeProc.running = true
    }

    function _stored(line) {
        const r = Note.parseStored(line)
        if (!r.ok) {
            root.notice(r.reason)
            root._busy = false
            root._next()
            return
        }
        sizer.pending = r.file
        sizer.source = Note.fileUrl(root.imageDir + "/" + r.file)
    }

    Process {
        id: storeProc
        stdout: StdioCollector { onStreamFinished: root._stored(String(this.text).split("\n")[0]) }
    }

    // Reads a stored picture's size off the GUI thread. sourceSize bounds the
    // decode; Qt never scales a picture up to it.
    Image {
        id: sizer
        property string pending: ""
        visible: false
        asynchronous: true
        cache: false
        sourceSize.width: 1600
        onStatusChanged: {
            if (sizer.pending === "") return
            if (sizer.status === Image.Ready) {
                root.insertImage(sizer.pending, sizer.implicitWidth, sizer.implicitHeight)
            } else if (sizer.status === Image.Error) {
                root.notice("That picture could not be read.")
            } else return
            sizer.pending = ""
            sizer.source = ""
            root._busy = false
            root._next()
        }
    }

    // Ctrl+V. The helper answers with what the clipboard holds.
    function paste() {
        if (pasteProc.running || root.readOnly) return
        root._scan()
        // Room for one more picture; with none, the helper refuses a picture
        // on the clipboard ("full") without storing it.
        const room = Note.pictureCapCheck(root._imageCount()).ok ? "1" : "0"
        pasteProc.command = ["bash", root.helper, "paste", root.imageDir, String(Note.IMAGE_CAP), String(Note.TEXT_CAP), room]
        pasteProc.running = true
    }
    Process {
        id: pasteProc
        stdout: StdioCollector {
            onStreamFinished: {
                const all = String(this.text)
                const nl = all.indexOf("\n")
                const head = (nl < 0 ? all : all.slice(0, nl)).trim()
                const rest = nl < 0 ? "" : all.slice(nl + 1)
                if (head === "text") root.insertText(rest)
                else if (head === "files") root.addPaths(Note.parseUriList(rest))
                else if (head.indexOf("big-text ") === 0) root.notice(Note.pasteTextCheck(Number(head.slice(9))).reason)
                else if (head === "full") root.notice(Note.pictureCapCheck(Note.PICTURE_CAP).reason)
                else if (head.indexOf("image ") === 0 || head.indexOf("big ") === 0 || head === "error") {
                    root._queue.push({ kind: "stored", line: head })
                    root._next()
                }
            }
        }
    }

    // Copy: the selection, or the whole note. A selection that is exactly one
    // picture copies the picture.
    function copy() {
        const a = root.hasSelection ? te.selectionStart : 0
        const b = root.hasSelection ? te.selectionEnd : te.length
        const m = root._rangeModel(a, b)
        if (b - a === 1 && m.objects.length === 1 && m.objects[0].type === "image") {
            const f = m.objects[0].file
            const ext = Note.extOf(f)
            Quickshell.execDetached(["bash", root.helper, "copy-image", root.imageDir + "/" + f,
                                     ext === "jpg" ? "image/jpeg" : "image/" + ext])
            root.notice("Picture copied")
            return
        }
        const text = Note.exportText(m)
        if (text === "") { root.notice("Nothing to copy"); return }
        copyProc.pending = text
        copyProc.running = false
        copyProc.running = true
        root.notice(root.hasSelection ? "Selection copied" : "Note copied")
    }
    Process {
        id: copyProc
        property string pending: ""
        // wl-copy reads its text from stdin, so a long note never meets the
        // argument length limit, then stays behind to own the selection.
        command: ["wl-copy"]
        stdinEnabled: true
        onStarted: {
            copyProc.write(copyProc.pending)
            copyProc.stdinEnabled = false
        }
        onExited: { copyProc.pending = ""; copyProc.stdinEnabled = true }
    }

    // Is each file a chip names still there? One process for all of them.
    function _checkFiles(ids) {
        if (ids.length === 0) return
        existsProc.ids = ids
        existsProc.command = ["bash", root.helper, "exists"].concat(ids.map(function (id) { return root.registry[id].path }))
        existsProc.running = true
    }
    Process {
        id: existsProc
        property var ids: []
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = String(this.text).split("\n")
                for (let i = 0; i < existsProc.ids.length; i++) {
                    const o = root.registry[existsProc.ids[i]]
                    if (o) o.missing = lines[i] !== "1"
                }
                root.regTick++
            }
        }
    }

    // A chip's file, with the default app. Checked first, so a file that has
    // gone since the note was opened says so instead of failing silently.
    function openFile(id) {
        const o = root.registry[id]
        if (!o) return
        openProbe.target = id
        openProbe.command = ["bash", root.helper, "exists", o.path]
        openProbe.running = true
    }
    Process {
        id: openProbe
        property int target: 0
        stdout: StdioCollector {
            onStreamFinished: {
                const o = root.registry[openProbe.target]
                if (!o) return
                o.missing = String(this.text).trim() !== "1"
                root.regTick++
                if (o.missing) { root.notice(o.name + " is no longer there or cannot be read"); return }
                Quickshell.execDetached(["xdg-open", o.path])
            }
        }
    }

    // The object right before or after the cursor, for Ctrl+Enter on a chip.
    function _objectAtCursor() {
        const p = te.cursorPosition
        for (const id in root.positions)
            if (root.positions[id] === p - 1 || root.positions[id] === p) return Number(id)
        return 0
    }

    TextMetrics {
        id: chipMetrics
        font.family: Theme.fontUi
        font.pixelSize: root.theme.typeBodySmall
    }
    FontMetrics { id: fm; font: te.font }

    // ── The text ─────────────────────────────────────────────────────────────
    Flickable {
        id: flick
        anchors.fill: parent
        clip: true
        contentWidth: root.wrap ? width : Math.max(width, te.implicitWidth)
        contentHeight: Math.max(height, te.implicitHeight)
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: root.wrap ? Flickable.VerticalFlick : Flickable.HorizontalAndVerticalFlick

        // The cursor stays in view as it moves.
        function ensureVisible(r) {
            if (contentX >= r.x) contentX = r.x
            else if (contentX + width <= r.x + r.width) contentX = r.x + r.width - width
            if (contentY >= r.y) contentY = r.y
            else if (contentY + height <= r.y + r.height) contentY = r.y + r.height - height
        }

        TextEdit {
            id: te
            objectName: "notepadText"
            width: root.wrap ? flick.width : Math.max(flick.width, implicitWidth)
            height: Math.max(flick.height, implicitHeight)
            textFormat: TextEdit.RichText
            readOnly: root.readOnly
            wrapMode: root.wrap ? TextEdit.Wrap : TextEdit.NoWrap
            font.family: root.mono ? Theme.fontMono : Theme.fontUi
            font.pixelSize: root.mono ? root.theme.typeMono : root.theme.typeBody
            color: Theme.textPrimary
            selectionColor: Theme.accentContainer
            selectedTextColor: Theme.textOnAccentContainer
            selectByMouse: true
            persistentSelection: true
            textMargin: root.theme.px(2)
            focus: true
            activeFocusOnTab: true
            Accessible.role: Accessible.EditableText
            Accessible.name: "Note"

            onCursorRectangleChanged: flick.ensureVisible(cursorRectangle)
            onSelectionStartChanged: root._noteSelection()
            onSelectionEndChanged: root._noteSelection()
            onTextChanged: {
                if (root._loading) return
                if (!root._replacing) root._afterReplace = null
                if (root._selObj) { root._selObj = false; root._structural = true }
                if (root._structural) root._rescan()
                root.edited()
            }
            onLengthChanged: root._rescan()
            onContentHeightChanged: root._rescan()
            onWidthChanged: root._rescan()
            onFontChanged: root._rescan()

            Keys.onPressed: function (event) {
                InputModality.key(event)
                const ctrl = (event.modifiers & Qt.ControlModifier) !== 0
                const shift = (event.modifiers & Qt.ShiftModifier) !== 0
                if (event.matches(StandardKey.Undo)) {
                    root._undo()
                    event.accepted = true
                    return
                }
                if (event.matches(StandardKey.Redo)) {
                    root._redo()
                    event.accepted = true
                    return
                }
                if (event.text === Note.OBJ) {
                    event.accepted = true      // not an object; see the header
                    return
                }
                if (event.matches(StandardKey.Paste) || (ctrl && shift && event.key === Qt.Key_V)) {
                    root.paste()
                } else if (event.matches(StandardKey.Copy)) {
                    // The selection only, as everywhere; the Copy button
                    // also copies a whole note.
                    if (root.hasSelection) root.copy()
                } else if (event.matches(StandardKey.Cut)) {
                    if (root.hasSelection) { root.copy(); te.remove(te.selectionStart, te.selectionEnd) }
                } else if (event.matches(StandardKey.Save)) {
                    root.saveRequested()
                } else if (event.matches(StandardKey.Open)) {
                    root.openRequested()
                } else if (ctrl && (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)) {
                    // Tab types a tab here, so Ctrl+Tab is the way out to the
                    // buttons.
                    root.toolbarRequested()
                } else if (event.key === Qt.Key_Escape) {
                    root.closeRequested()
                } else if (ctrl && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
                    const id = root._objectAtCursor()
                    if (id && root.registry[id].type === "file") root.openFile(id)
                } else {
                    return
                }
                event.accepted = true
            }

            // The overlays: pictures and file chips over their placeholders.
            Repeater {
                model: root._ids
                delegate: Item {
                    id: ov
                    required property int modelData
                    readonly property var obj: { root.regTick; return root.registry[ov.modelData] }
                    readonly property int pos: root.positions[ov.modelData] === undefined ? -1 : root.positions[ov.modelData]
                    readonly property rect r0: { root.layoutTick; return ov.pos < 0 ? Qt.rect(0, 0, 0, 0) : te.positionToRectangle(ov.pos) }
                    readonly property rect r1: { root.layoutTick; return ov.pos < 0 ? Qt.rect(0, 0, 0, 0) : te.positionToRectangle(ov.pos + 1) }
                    readonly property bool selected: ov.pos >= te.selectionStart && ov.pos < te.selectionEnd
                    readonly property bool isImage: !!ov.obj && ov.obj.type === "image"
                    visible: ov.pos >= 0 && !!ov.obj
                    x: ov.r0.x
                    width: ov.r1.y === ov.r0.y ? Math.max(1, ov.r1.x - ov.r0.x)
                                               : (ov.isImage ? Note.displaySize(ov.obj.w, ov.obj.h, root._maxImageW()).w : root.theme.px(80))
                    height: ov.isImage ? Math.round(width * ov.obj.h / Math.max(1, ov.obj.w)) : root.chipH
                    y: ov.r0.y + ov.r0.height - fm.descent - height

                    Image {
                        anchors.fill: parent
                        visible: ov.isImage
                        source: ov.isImage ? Note.fileUrl(root.imageDir + "/" + ov.obj.file) : ""
                        asynchronous: true
                        fillMode: Image.PreserveAspectFit
                        sourceSize.width: Math.ceil(ov.width * 2)
                        smooth: true
                        Accessible.role: Accessible.Graphic
                        Accessible.name: "Picture"
                    }
                    Rectangle {
                        anchors.fill: parent
                        visible: ov.isImage && ov.selected
                        color: Theme.accentContainer
                        opacity: 0.45
                        radius: root.theme.radiusXS
                    }
                    MouseArea {
                        anchors.fill: parent
                        visible: ov.isImage
                        cursorShape: Qt.ArrowCursor
                        // A click selects the picture: Backspace removes it,
                        // Copy copies it.
                        onClicked: { te.forceActiveFocus(); te.select(ov.pos, ov.pos + 1) }
                    }

                    RimePressable {
                        id: chip
                        anchors.fill: parent
                        visible: !ov.isImage
                        radius: root.theme.radiusS
                        focusOnPress: false
                        activeFocusOnTab: false
                        Accessible.name: ov.isImage || !ov.obj ? "" : "File " + ov.obj.name + (ov.obj.missing ? ", missing" : "")
                        onActivated: root.openFile(ov.modelData)

                        Rectangle {
                            anchors.fill: parent
                            radius: chip.radius
                            color: ov.selected ? Theme.accentContainer : chip.tint(Theme.surfaceHigh)
                            border.width: 1
                            border.color: Theme.outlineSoft
                            Behavior on color { MotionColor { role: "hover" } }
                        }
                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: root.theme.px(6)
                            anchors.rightMargin: root.theme.px(6)
                            spacing: root.theme.px(6)
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: ov.obj && ov.obj.missing ? "󰈅" : "󰈔"
                                font.family: Theme.fontIcon
                                font.pixelSize: root.theme.typeIcon
                                color: ov.obj && ov.obj.missing ? Theme.textTertiary : Theme.iconDefault
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - root.theme.px(18) - parent.spacing
                                text: ov.isImage || !ov.obj ? "" : ov.obj.name
                                textFormat: Text.PlainText
                                elide: Text.ElideMiddle
                                font.family: Theme.fontUi
                                font.pixelSize: root.theme.typeBodySmall
                                font.strikeout: !!ov.obj && ov.obj.missing
                                color: ov.selected ? Theme.textOnAccentContainer
                                     : ov.obj && ov.obj.missing ? Theme.textTertiary : Theme.textPrimary
                            }
                        }
                    }
                }
            }
        }
    }

    // Shown over an empty pad.
    Text {
        x: te.textMargin; y: te.textMargin
        visible: te.length === 0 && !te.preeditText
        text: "Write something, or paste a picture or a file."
        font: te.font
        color: Theme.textTertiary
    }

    // The middle button pastes the primary selection, HTML and all, from
    // inside TextEdit. Not here.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.MiddleButton
        onPressed: function (mouse) { mouse.accepted = true }
    }

    // Files and text dragged in.
    DropArea {
        anchors.fill: parent
        onEntered: function (drag) {
            if (drag.hasUrls || drag.hasText) drag.accept(Qt.CopyAction)
            else drag.accepted = false
        }
        onDropped: function (drop) {
            const p = te.positionAt(drop.x + flick.contentX - te.x, drop.y + flick.contentY - te.y)
            te.forceActiveFocus()
            te.cursorPosition = p
            if (drop.hasUrls) {
                root.addPaths(Note.parseUriList(drop.urls.map(function (u) { return String(u) }).join("\n")))
            } else if (drop.hasText) {
                root.insertText(drop.text)
            }
            drop.accept(Qt.CopyAction)
        }
    }
}
