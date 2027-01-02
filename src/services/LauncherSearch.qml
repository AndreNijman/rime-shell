import QtQuick
import Quickshell.Io
import "../"
import "../components"
import "../nexus"
import "answer.js" as Answer
import "search.js" as Search

// Rime Search without a face: the query, the rows, which one is selected, the
// preview and what running a row does. AppLauncher.qml (the classic Dashboard)
// and bar/panels/DashAppsPage.qml (the new top bar's) are views of it. The rules it
// follows are described at the top of AppLauncher.qml.
Item {
    id: root

    // What the view does when asked.
    signal showRow(int index)      // scroll until it is in sight
    signal cleared()               // empty the field
    signal wantsKeys()             // give the field the keyboard
    signal arrived()               // it was just opened

    // "A user can genuinely see this right now" — window visibility AND page
    // selection AND not locked, handed down by Dashboard. Item `visible` is not
    // a substitute: an Item inside a hidden window still reports visible, which
    // is how the stats page once kept six pollers running after the dashboard
    // was closed.
    property bool onScreen: false

    // "The user just asked for the launcher": the Dashboard is open on this
    // page. Every open, and every switch to this page, starts here with an
    // empty field that has the keys. Item `visible` cannot say it: a close
    // hides the window, not the page, so a reopen of the same page changes
    // nothing visible, and the page is created already visible on its first
    // open. Both used to leave the keys with the item the Dashboard's close
    // focuses, until a few closes and opens happened to flip the page.
    property bool summoned: false

    property int  selIndex: -1
    property string query: ""

    // ── The pointer only selects when it MOVES ───────────────────────────────
    // A row used to take the selection on `entered`, and `entered` fires for a
    // row that arrives under a pointer that never moved: the launcher opening
    // where the mouse happens to rest, the list refiltering as you type, a
    // keyboard scroll. Enter then opened the row under the resting pointer
    // instead of the one the keyboard picked. So a row takes the selection only
    // when the pointer's position IN THE WINDOW differs from the last one seen.
    // Rows sliding under a still pointer move in the window; the pointer does not.
    property real _ptrX: NaN
    property real _ptrY: NaN

    function _pointerAt(item, x, y, index) {
        const p = item.mapToItem(null, x, y)
        const moved = !isNaN(root._ptrX)
            && (Math.abs(p.x - root._ptrX) >= 1 || Math.abs(p.y - root._ptrY) >= 1)
        root._ptrX = p.x
        root._ptrY = p.y
        if (moved && root.selIndex !== index)
            root.selIndex = index
    }

    function _forgetPointer() {
        root._ptrX = NaN
        root._ptrY = NaN
    }

    onOnScreenChanged: root._forgetPointer()

    readonly property bool   answerMode:  query.trim().charAt(0) === "?"
    readonly property string answerQuery: answerMode ? query.trim().substring(1).trim() : ""

    // Local arithmetic first: it is instant, works offline, and spends no API
    // quota on "?12*7".
    readonly property var calculation: answerMode ? Answer.calculate(answerQuery) : ({ valid: false })

    // ── Demand ────────────────────────────────────────────────────────────────
    // Nothing in the search stack runs unless this page is in front of someone.
    ServiceRef { service: SearchService; active: root.onScreen }
    // Window enumeration costs a subprocess on Hyprland, so the windows
    // provider's data source is refcounted too and handed back on close.
    ServiceRef { service: CompositorService.windowsRef; active: root.onScreen }

    // The query goes to the service only while this page is live, so a second
    // monitor's copy of the dashboard cannot write over the one being typed in.
    Binding {
        target: SearchService
        property: "query"
        value: root.query
        when: root.onScreen
    }

    // ── Results ───────────────────────────────────────────────────────────────
    readonly property var _liveRows: {
        if (answerMode) return answerRows()
        if (query.trim() === "") return SearchService.restingRows
        return SearchService.results.concat(providers.rows)
    }
    // The resting list is held through the moments the service has none: the
    // search stack is released the instant this page stops being on screen,
    // and re-reads when it comes back, so the page used to flip to "No apps
    // found" while it faded out (and for a beat as it faded in). A query
    // that finds nothing still says so — only the resting list is held.
    property var _restingHeld: []
    on_LiveRowsChanged: if (!root.answerMode && root.query.trim() === "" && root._liveRows.length > 0)
        root._restingHeld = root._liveRows
    // A view that shows the rows in another order says so here (rows => rows):
    // the selection walks the order on screen.
    property var arrange: rows => rows
    readonly property var filtered: root.arrange((!root.answerMode && root.query.trim() === "" && root._liveRows.length === 0)
                                    ? root._restingHeld : root._liveRows)

    // ── The launcher-provider extension point ─────────────────────────────────
    // Non-visual: it hosts one Loader per granted provider, feeds each the
    // debounced query, and exposes the sanitised rows. See PluginLauncher.qml.
    PluginLauncher {
        id: providers
        query: root.query
    }

    // ── The preview ───────────────────────────────────────────────────────────
    // `previewRow` is the row the panel is describing. `previewId` is its
    // identity, and the commit rule compares it against the identity of the row
    // that is selected RIGHT NOW — so a preview left open while the selection
    // moved cannot commit the row it is no longer pointing at.
    property var previewRow: null
    readonly property string previewId: Search.rowId(root.previewRow)
    readonly property var previewInfo:
        root.previewRow ? SearchService.preview(root.previewRow) : null

    readonly property var selectedRow:
        (root.selIndex >= 0 && root.selIndex < root.filtered.length)
            ? root.filtered[root.selIndex] : null
    readonly property string selectedId: Search.rowId(root.selectedRow)

    // ── The selection is anchored to a ROW, not to an index ───────────────────
    // Search.merge() is independent of which provider answered first, so the
    // order is stable — but it is not stable against rows being INSERTED, and
    // they are: `rime project list` lands about 160 ms after typing stops, and
    // a project that scores above the selection appears ABOVE it. The integer
    // index then points one row further down than the user is looking at, and
    // the next thing they press acts on something they did not choose.
    //
    // A non-safe row is protected from that by the preview gate — the commit
    // rule refuses when the previewed row and the selected row differ, which is
    // exactly this situation. A safe row is not, and "Enter opened the wrong
    // application" is a bad enough outcome on its own.
    //
    // So the id of the selected row is remembered, and a changed list is
    // searched for it. Falling back to the top rather than to the old index:
    // if the row genuinely went away, the first result is the honest answer and
    // whatever now sits at that index is a coincidence.
    property string _anchorId: ""

    // Reads `filtered`, not the `selectedRow` binding. On a page created
    // already summoned, _arrive() sets selIndex before `filtered` has its
    // first value; reading selectedRow here evaluated it, its read of
    // `filtered` fired onFilteredChanged, and _reanchor() wrote selIndex while
    // selectedRow was still evaluating: "Binding loop detected" on every
    // first open. The row is the same one either way.
    onSelIndexChanged: root._anchorId = Search.rowId(
        (root.selIndex >= 0 && root.selIndex < root.filtered.length) ? root.filtered[root.selIndex] : null)

    onFilteredChanged: root._reanchor()

    function _reanchor() {
        if (root._anchorId !== "") {
            for (var i = 0; i < root.filtered.length; i++) {
                if (Search.rowId(root.filtered[i]) === root._anchorId) {
                    if (root.selIndex !== i) {
                        root.selIndex = i
                        root.showRow(i)
                    }
                    return
                }
            }
        }
        root.selIndex = root.filtered.length > 0 ? 0 : -1
    }

    function closePreview() {
        root.previewRow = null
        SearchService.forgetResolve()
    }

    function openPreview(row) {
        root.previewRow = row
        // `rime resolve` is started HERE — by activation — and never by
        // selection. Arrowing down twenty package rows must not run twenty of
        // them: resolve reaches the package metadata and dnf5 may refresh it
        // over the network.
        const info = SearchService.preview(row)
        if (info && info.resolves)
            SearchService.resolve(row.arg)
    }

    // ── The one decision point ────────────────────────────────────────────────
    // Every path that could run something — Enter, Ctrl+Enter, a click on a
    // row, the Run control — arrives here, and the verdict comes from
    // search.js. There is deliberately no second route: a click handler that
    // called activate() directly would be a way to run a destructive action
    // with no preview, and it would be invisible to every test that matters.
    function press(key, ctrl) {
        const row = root.selectedRow
        if (!row) return

        const verdict = Search.commitDecision({
            "klass":       row.klass,
            "key":         key,
            "ctrl":        ctrl === true,
            "previewedId": root.previewId,
            "selectedId":  root.selectedId
        })

        if (verdict === Search.COMMIT.PREVIEW) {
            root.openPreview(row)
            return
        }
        if (verdict === Search.COMMIT.RUN) {
            root.activate(row)
            return
        }
        // COMMIT.REFUSE. A Ctrl+Enter that arrived with no preview open, or
        // with the selection somewhere else, does nothing at all — it does not
        // fall through to a preview, because a chord that sometimes previews
        // and sometimes runs is a chord nobody can trust.
    }

    // ── Rows shown in "?" mode ────────────────────────────────────────────────
    // Wolfram state is read live, so the row updates in place from "asking" to
    // the answer without rebuilding the list.
    function answerRows() {
        if (answerQuery === "")
            return [{ kind: "hint", name: "Type a question after ?  —  e.g. ?density of aluminium * 2",
                      klass: "safe", payload: "", icon: "", glyph: "󰋼" }]

        var rows = []
        if (calculation.valid) {
            rows.push({ kind: "calculation",
                        name:  calculation.expression + " = " + calculation.formatted,
                        klass: "safe", payload: calculation.formatted,
                        icon: "", glyph: "󰃬" })
            return rows
        }

        if (!_usedWolfram)
            rows.push({ kind: "hint", name: "Press Enter or wait to ask Wolfram|Alpha",
                        klass: "safe", payload: "", icon: "", glyph: "󰋼" })
        else if (WolframService.busy)
            rows.push({ kind: "hint", name: "Asking Wolfram|Alpha…",
                        klass: "safe", payload: "", icon: "", glyph: "󰋼" })
        else if (WolframService.queryText === answerQuery && WolframService.answer !== "")
            rows.push({ kind: "answer", name: WolframService.answer,
                        klass: "safe", payload: WolframService.answer,
                        icon: "", glyph: "󰪚" })
        else if (WolframService.queryText === answerQuery && WolframService.error !== "")
            rows.push({ kind: "hint", name: WolframService.error,
                        klass: "safe", payload: "", icon: "", glyph: "󰋼" })
        else
            rows.push({ kind: "hint", name: "Press Enter or wait to ask Wolfram|Alpha",
                        klass: "safe", payload: "", icon: "", glyph: "󰋼" })
        return rows
    }

    // True once this launcher session has actually used WolframService. It
    // gates every other reference to the singleton so a plain search never
    // instantiates it, never reads its credential file and never resets it.
    property bool _usedWolfram: false

    function _forgetAnswer() {
        if (!_usedWolfram) return
        WolframService.reset()
        _usedWolfram = false
    }

    function _askWolfram() {
        _usedWolfram = true
        WolframService.ask(answerQuery)
    }

    // A question is only sent once typing pauses, and never when the local
    // parser already answered it.
    onQueryChanged: {
        askDebounce.stop()
        root.closePreview()
        // A new query starts at the top. The anchor only survives a list that
        // changed underneath an UNCHANGED query — which is what an arriving
        // subprocess answer is — so it is dropped here rather than dragging the
        // previous query's selection into the next one.
        root._anchorId = ""
        if (!answerMode || answerQuery === "" || calculation.valid) {
            _forgetAnswer()
            return
        }
        if (!_usedWolfram || WolframService.queryText !== answerQuery)
            askDebounce.restart()
    }

    Timer {
        id: askDebounce
        interval: 500
        onTriggered: {
            if (root.answerMode && root.answerQuery !== "" && !root.calculation.valid)
                root._askWolfram()
        }
    }

    // A page created already summoned can see both: the binding's first value
    // may signal a change, and onCompleted is the guarantee. _arrive() twice is
    // the same empty, focused field.
    onSummonedChanged: root._arrive()
    Component.onCompleted: if (root.summoned) root._arrive()

    function _arrive() {
        askDebounce.stop()
        // Leaving (a close, another page): nothing may take the keys back, and
        // the preview and answer stay on screen while the surface animates
        // away; the next arrival clears them.
        if (!root.summoned) {
            focusTimer.stop()
            return
        }
        _forgetAnswer()
        root.closePreview()
        root.query     = ""
        root.selIndex  = 0
        root._forgetPointer()
        root.cleared()
        // Focus now, so the first key typed is not lost; the timer is the
        // fallback for the open, when the window's own keyboard grab lands
        // a few milliseconds after the Dashboard opens.
        root.wantsKeys()
        focusTimer.restart()
        root.arrived()
    }

    Timer {
        id: focusTimer
        interval: 60
        onTriggered: root.wantsKeys()
    }

    // ── Launch ────────────────────────────────────────────────────────────────
    Process {
        id: launcher
        command: []
        running: false
    }

    // Launch a plain Exec string. Only used for entries that arrived without a
    // DesktopEntry behind them; DesktopEntry-backed rows go through
    // DesktopExec.launch().
    //
    // This comment used to say those rows went through entry.execute(), "which
    // respects Terminal=, Path= and Exec field codes". Two thirds of that was
    // true. tests/run-terminal-entry-test.sh measured the third under a headless
    // compositor: execute() parses Terminal=true into runInTerminal and then
    // starts the program on pipes anyway, so nvim — Terminal=true, shipped in
    // the image, unremovable by rime-pkg because the image already provides it —
    // could be clicked and did nothing. DesktopExec is that missing third.
    function launch(exec) {
        launcher.command = ["bash", "-c", "setsid " + exec + " &>/dev/null &"]
        launcher.running = false
        launcher.running = true
        Popups.dashboardOpen = false
    }

    function activate(entry) {
        if (entry.kind === "hint") {
            // Enter on "waiting to ask" sends the question immediately instead
            // of waiting out the debounce; on any other hint there is nothing
            // to do and the launcher stays open.
            if (root.answerMode && root.answerQuery !== "" && !root.calculation.valid
                && !(root._usedWolfram && WolframService.busy)) {
                askDebounce.stop()
                root._askWolfram()
            }
            return
        }
        // ── A plugin row ──────────────────────────────────────────────────────
        // Handled here, ABOVE the DesktopEntry and Exec branches below. A row
        // that fell through to those would be running a command chosen by
        // third-party code, which is the `system` permission — refused at load,
        // by design. Manifest.launcherResults() cannot produce a row carrying
        // `entry` or `exec`, and this branch means the ordering does not
        // depend on that staying true.
        //
        // What is copied is the row's TITLE — the string the user just read.
        // A provider row has no hidden payload, so there is nothing here that
        // could put something other than the visible text on the clipboard.
        // The plugin is then told which of its rows was chosen, by index, so it
        // can react inside whatever it was granted.
        if (entry.kind === "plugin") {
            ClipboardService.copyText(entry.name)
            providers.notifyActivated(entry.pluginId, entry.index)
            Popups.dashboardOpen = false
            return
        }
        if (entry.kind === "answer" || entry.kind === "calculation") {
            ClipboardService.copyText(entry.payload)
            Popups.dashboardOpen = false
            return
        }
        // ── A built-in row that names an action ───────────────────────────────
        // Reached only through press() → Search.commitDecision(), which is why
        // there is no class check here: by the time a non-safe row arrives, the
        // rule has already been applied and a preview has already been shown.
        // Putting a second check here would be a second rule, free to drift.
        if ((entry.action ?? "") !== "") {
            root._perform(entry)
            return
        }
        if (entry.kind === "clip") {
            ClipboardService.copyEntry(entry.payload)
            Popups.dashboardOpen = false
            return
        }
        if (entry.kind === "window") {
            CompositorService.focusWindow(entry.payload)
            Popups.dashboardOpen = false
            return
        }
        if (entry.kind === "setting") {
            NexusState.openAt(entry.payload, Popups.dashboardScreen)
            if (entry.arg) NexusState.jumpTo(entry.payload, entry.arg)   // the row itself
            Popups.dashboardOpen = false
            return
        }
        if (entry.kind === "command" && entry.payload === "agents") {
            Popups.dashboardPage = "agents"
            return
        }
        if (entry.entry) {
            LauncherState.recordLaunch(entry.payload)
            DesktopExec.launch(entry.entry)
            Popups.dashboardOpen = false
            return
        }
        launch(entry.exec)
    }

    // Perform an action from the ACTIONS table. Two mechanisms and no third:
    // the compositor adapter for the actions that are compositor operations,
    // and SearchService.runAction — which builds the argv from the table — for
    // everything else. Neither one takes a command from a row.
    function _perform(row) {
        if (row.action === "window.close") {
            CompositorService.closeWindow(row.arg)
            root.closePreview()
            Popups.dashboardOpen = false
            return
        }
        if (row.action === "os.update") {
            // In the background, and Settings shows it (UpdateRunService).
            const screen = Popups.dashboardScreen
            root.closePreview()
            Popups.dashboardOpen = false
            UpdateRunService.start(screen)
            return
        }
        if (SearchService.runAction(row)) {
            root.closePreview()
            Popups.dashboardOpen = false
        }
    }

    // A folder row does not open a file manager; it continues the search inside
    // itself, which is what a path-completing text field is for.
    function _isFolder(row) {
        return row && row.kind === "file"
               && String(row.payload).charAt(String(row.payload).length - 1) === "/"
    }
}
