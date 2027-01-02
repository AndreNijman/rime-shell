import QtQuick
import Quickshell.Io
import "../"
import "../components/controls"
import "../components"

// KanbanBoard — three columns, JSON at $HOME/.config/rime-shell/src/user_data/tasks.json,
// or the tasks of a program of the user's own (TaskSource.qml, docs/tasks.md).
//
// Key behaviours:
//   • Draft: task only saved when Enter pressed or focus lost with text.
//   • Arrow move: card appears in new column offset by ±dir*36px, springs
//     to 0 with OutBack overshoot (rubber-band feel).
//   • Due date: mini calendar + optional time picker, both optional.
//     Time-only → today's date prepended automatically.
//   • Delete confirm: Enter = confirm, Esc = cancel; only active when overlay
//     is showing; dashboard close cancels automatically.

Item {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }   // P1-040: this output's sizes

    focus: true

    // ── Persistent state ──────────────────────────────────────────────────────
    property var    _tasks:    []
    property int    _nextId:   0
    property string _filePath: ""

    // ── Tasks kept somewhere else (TaskSource.qml) ────────────────────────────
    readonly property bool src: TaskSource.active
    property string _group: ""           // the group shown, "" for all
    property string _addGroup: ""        // where the last new task went
    readonly property string _newGroup: {
        const has = g => g !== "" && TaskSource.groups.some(x => x.id === g)
        return has(root._group) ? root._group : has(root._addGroup) ? root._addGroup : TaskSource.groups.length ? TaskSource.groups[0].id : ""
    }
    function _groupName(id) { const g = TaskSource.groups.find(x => x.id === id); return g ? g.name : id }
    function _of(id) { return root._tasks.find(t => t.id === id) || null }
    function _locked(id) { const t = root._of(id); return !!(t && t.locked) }

    // A new list makes every card anew. Not under somebody's typing, dragging or picking.
    property Item _field: null
    property int  _drags: 0
    readonly property bool _hold: root._field !== null || root._drags > 0 || root.pickerTaskId >= 0 || root.delConfirmId >= 0
    on_HoldChanged: if (!root._hold) Qt.callLater(root._takeSource)
    function _takeSource(forced) {
        if (!root.src || !TaskSource.fresh || (root._hold && forced !== true)) return
        if (JSON.stringify(root._tasks) !== JSON.stringify(TaskSource.tasks)) root._tasks = TaskSource.tasks
        if (forced === true) {           // what was held may have gone
            root._drags = 0
            if (!root._of(root.delConfirmId)) root.delConfirmId = -1
            if (!root._of(root.pickerTaskId)) root.pickerTaskId = -1
        }
        if (root._group !== "" && !TaskSource.groups.some(g => g.id === root._group)) root._group = ""
        for (const t of root._tasks) if (root._expanded[t.id]) { TaskSource.show(t.ref); break }
    }
    Connections {
        target: TaskSource
        function onListed(forced) { root._takeSource(forced) }
        function onActiveChanged() { root._tasks = []; root._group = ""; root._takeSource(true) }
    }
    readonly property bool _looking: root.visible && Popups.dashboardOpen
    property bool _watching: false
    function _watch(on) { if (on !== root._watching) { root._watching = on; TaskSource.watchers += on ? 1 : -1 } }
    on_LookingChanged: {
        root._watch(root._looking)
        // A field keeps the focus while the page is shut; with nothing typed it holds nothing up.
        if (!root._looking && root._field && root._field.untouched) root._field = null
    }
    Component.onCompleted: { root._watch(root._looking); if (!TaskSource.checked) TaskSource.check(); root._takeSource(true) }
    Component.onDestruction: root._watch(false)

    // ── Animation tracking ────────────────────────────────────────────────────
    // Plain objects — mutated in-place, no signal needed, checked once per card.
    property var _newCardIds:      ({})   // id → true  (y slide-in on creation)
    property var _entryDirections: ({})   // id → dir   (x spring on column move)

    // ── Delete confirm ────────────────────────────────────────────────────────
    property int delConfirmId: -1   // task id with overlay open, -1 = none

    // ── Due date picker state ─────────────────────────────────────────────────
    property int    pickerTaskId:  -1
    property int    pickerYear:    0
    property int    pickerMonth:   0
    property int    pickerDay:     0     // 0 = date not selected
    property bool   pickerHasTime: false
    property int    pickerTimeH:   12
    property int    pickerTimeM:   0
    property var    pickerDays:    []
    // Opened from the keyboard: focus goes into the picker, and back to the
    // card's Due button when it closes (UI/UX roadmap v3 Phase 21). A pointer
    // open leaves focus alone, so no ring lights for a click.
    property bool   _pickerByKey:  false
    property int    _pickerLastId: -1

    // Cards with their details open, by task id. Every edit replaces _tasks,
    // and the column Repeaters rebuild every card from the new array — so a
    // card's own `showExtra` was lost on each edit: picking an urgency closed
    // the panel the chip sits in, under the pointer as under the keyboard.
    property var    _expanded:     ({})
    function _setExpanded(id, on) {
        const m = root.src ? ({}) : Object.assign({}, root._expanded)   // a source is asked about one at a time
        if (on && root.src) { const t = root._of(id); if (t) TaskSource.show(t.ref) }
        if (on) m[id] = true
        else    delete m[id]
        root._expanded = m
    }
    // The same rebuild destroys the control that has focus. A keyboard edit
    // names the control it came from, and focus is put back on the rebuilt
    // card's twin once the Repeater has made it.
    function _refocus(id, what, arg) {
        Qt.callLater(function () {
            const col = root._columnOf(id)
            const t = col >= 0 ? colRepeater.itemAt(col) : null
            const c = t ? t._cardFor(id) : null
            if (c) c.focusControl(what, arg)
        })
    }

    readonly property var _monthNames: [
        "January","February","March","April","May","June",
        "July","August","September","October","November","December"
    ]
    readonly property var _dowNames: ["Su","Mo","Tu","We","Th","Fr","Sa"]

    // ── Boot: resolve $HOME → create file if missing → load ──────────────────
    Process {
        command: ["bash", "-c", "echo $HOME"]
        running: TaskSource.checked && !root.src
        stdout: SplitParser {
            onRead: function(line) {
                var h = line.trim()
                if (h === "") return
                root._filePath = h + "/.config/rime-shell/src/user_data/tasks.json"
                mkProc.command = [
                    "bash", "-c",
                    "[ -f '" + root._filePath + "' ] || " +
                    "(mkdir -p \"$HOME/.config/rime-shell/src/user_data\" && " +
                    "printf '%s' '{\"tasks\":[],\"nextId\":0}' > '" + root._filePath + "')"
                ]
                mkProc.running = false; mkProc.running = true
            }
        }
    }

    Process {
        id: mkProc; command: []; running: false
        onRunningChanged: {
            if (!running && root._filePath !== "") {
                rdProc.command = ["cat", root._filePath]
                rdProc.running = false; rdProc.running = true
            }
        }
    }

    Process {
        id: rdProc; command: []; running: false
        stdout: StdioCollector {
            id: rdBuf
            onStreamFinished: {
                if (root.src) return
                try {
                    var o = JSON.parse(rdBuf.text)
                    root._tasks  = o.tasks  || []
                    root._nextId = o.nextId || 0
                } catch(e) { root._tasks = []; root._nextId = 0 }
            }
        }
    }

    // ── Save ──────────────────────────────────────────────────────────────────
    function _save() {
        if (root.src || _filePath === "") return
        var s = JSON.stringify({ tasks: _tasks, nextId: _nextId })
        wrProc.command = [
            "bash", "-c",
            "printf '%s' \"$1\" > \"$2\"",
            "--", s, _filePath
        ]
        wrProc.running = false; wrProc.running = true
    }
    Process { id: wrProc; command: []; running: false }

    // ── Reset state when dashboard closes ─────────────────────────────────────
    Connections {
        target: Popups
        function onDashboardOpenChanged() {
            if (!Popups.dashboardOpen) {
                root.delConfirmId = -1
                root.pickerTaskId = -1
            }
        }
    }

    // ── Mutations ─────────────────────────────────────────────────────────────
    function _addTask(col, title) {
        if (root.src) {
            const g = root._newGroup, ref = "new " + Date.now()
            root._addGroup = g
            root._tasks = [{ id: TaskSource.idOf(ref), ref: ref, title: title, column: col, urgency: "", dueDate: "", group: g,
                             tag: "", note: "Saving…", tone: "", locked: "This task is being saved.", url: "", say: "" }].concat(root._tasks)
            TaskSource.change({ do: "add", title: title, column: col, group: g })
            return
        }
        var id   = root._nextId++
        var list = root._tasks.slice()
        list.unshift({ id: id, title: title, column: col, urgency: "", dueDate: "" })
        root._newCardIds = Object.assign({}, root._newCardIds, { [id]: true })
        root._tasks = list
        _save()
    }

    function _moveTask(id, dir) {
        var list = root._tasks.slice()
        for (var i = 0; i < list.length; i++) {
            if (list[i].id !== id) continue
            var nc = list[i].column + dir
            if (nc < 0 || nc > 2) return
            // Record direction before model changes so new card can read it
            root._entryDirections = Object.assign({}, root._entryDirections, { [id]: dir })
            list[i] = Object.assign({}, list[i], { column: nc })
            break
        }
        root._tasks = list
        if (root.src && root._of(id)) TaskSource.change({ do: "move", id: root._of(id).ref, column: root._of(id).column })
        _save()
    }

    function _removeTask(id) {
        const gone = root._of(id)
        if (root.src && gone) TaskSource.change({ do: "remove", id: gone.ref })
        root._tasks = root._tasks.filter(function(t) { return t.id !== id })
        if (root.delConfirmId === id) root.delConfirmId = -1
        _save()
    }

    // Which column a task id is currently in, or -1 if it no longer exists —
    // looked up before a mutation so the keyboard delete path (below) can
    // hand focus back to the column the task actually came from (UI/UX
    // roadmap v3 Phase 21).
    function _columnOf(id) {
        for (var i = 0; i < root._tasks.length; i++)
            if (root._tasks[i].id === id) return root._tasks[i].column
        return -1
    }

    function _patchTask(id, key, val) {
        var list = root._tasks.slice()
        for (var i = 0; i < list.length; i++) {
            if (list[i].id !== id) continue
            var t = Object.assign({}, list[i]); t[key] = val; list[i] = t; break
        }
        root._tasks = list
        if (root.src && root._of(id)) TaskSource.change({ do: "set", id: root._of(id).ref, key: key, value: val })
        _save()
    }

    // ── Urgency helpers ───────────────────────────────────────────────────────
    function _urgColor(u) {
        if (u === "high" || u === "urgent") return Theme.danger
        if (u === "medium") return Theme.warning
        if (u === "low")    return Theme.success
        return "transparent"
    }
    function _urgLabel(u) {
        if (u === "high")   return "High"
        if (u === "medium") return "Med"
        if (u === "low")    return "Low"
        if (u === "urgent") return "Urgent"
        return ""
    }

    // ── Due date helpers ──────────────────────────────────────────────────────
    function _zp2(n) { return n < 10 ? "0" + n : "" + n }

    function _formatDue(s) {
        if (!s || s === "") return ""
        var months = ["Jan","Feb","Mar","Apr","May","Jun","Jul","Aug","Sep","Oct","Nov","Dec"]
        var now = new Date()
        var todayStr = now.getFullYear() + "-" + _zp2(now.getMonth()+1) + "-" + _zp2(now.getDate())
        var datePart = s.length >= 10 ? s.substring(0, 10) : ""
        var timePart = s.length >= 16 ? s.substring(11, 16) : ""
        var dateLabel = ""
        if (datePart !== "") {
            if (datePart === todayStr) dateLabel = "Today"
            else {
                var dp = datePart.split("-")
                dateLabel = months[parseInt(dp[1]) - 1] + " " + parseInt(dp[2])
            }
        }
        if (dateLabel !== "" && timePart !== "") return dateLabel + "  " + timePart
        if (dateLabel !== "") return dateLabel
        if (timePart !== "") return "Today  " + timePart
        return ""
    }

    // ── Picker helpers ────────────────────────────────────────────────────────
    function _openPicker(taskId) {
        root._pickerLastId = taskId
        root.pickerTaskId  = taskId
        var now = new Date()
        root.pickerYear    = now.getFullYear()
        root.pickerMonth   = now.getMonth()
        root.pickerDay     = 0
        root.pickerHasTime = false
        root.pickerTimeH   = 12
        root.pickerTimeM   = 0

        for (var i = 0; i < root._tasks.length; i++) {
            if (root._tasks[i].id !== taskId) continue
            var s = root._tasks[i].dueDate || ""
            if (s === "") break
            var dp2 = s.length >= 10 ? s.substring(0, 10) : ""
            var tp  = s.length >= 16 ? s.substring(11, 16) : ""
            if (dp2 !== "") {
                var p = dp2.split("-")
                root.pickerYear  = parseInt(p[0])
                root.pickerMonth = parseInt(p[1]) - 1
                root.pickerDay   = parseInt(p[2])
            }
            if (tp !== "") {
                var tParts = tp.split(":")
                root.pickerTimeH   = parseInt(tParts[0]) || 0
                root.pickerTimeM   = parseInt(tParts[1]) || 0
                root.pickerHasTime = true
            }
            break
        }
        _rebuildPickerDays()
    }

    function _rebuildPickerDays() {
        var firstDow   = new Date(root.pickerYear, root.pickerMonth, 1).getDay()
        var daysInMon  = new Date(root.pickerYear, root.pickerMonth + 1, 0).getDate()
        var daysInPrev = new Date(root.pickerYear, root.pickerMonth, 0).getDate()
        var days = []
        for (var p = firstDow - 1; p >= 0; p--)
            days.push({ n: daysInPrev - p, cur: false })
        for (var d = 1; d <= daysInMon; d++)
            days.push({ n: d, cur: true })
        var tail = 42 - days.length
        for (var t = 1; t <= tail; t++)
            days.push({ n: t, cur: false })
        root.pickerDays = days
    }

    onPickerYearChanged:  _rebuildPickerDays()
    onPickerMonthChanged: _rebuildPickerDays()

    onPickerTaskIdChanged: {
        if (root.pickerTaskId >= 0 || root._pickerLastId < 0) return
        const id = root._pickerLastId, byKey = root._pickerByKey
        root._pickerLastId = -1
        root._pickerByKey  = false
        if (!byKey) return
        const col = root._columnOf(id)
        const t = col >= 0 ? colRepeater.itemAt(col) : null
        if (!t) return
        t._curId = id
        const c = t._cardFor(id)
        if (c) c.focusDue()
        else   t.flick.forceActiveFocus()
    }

    function _commitPicker() {
        if (root.pickerTaskId < 0) return
        var datePart = "", timePart = ""
        if (root.pickerDay > 0) {
            var m = root.pickerMonth + 1
            datePart = root.pickerYear + "-" + _zp2(m) + "-" + _zp2(root.pickerDay)
        }
        if (root.pickerHasTime)
            timePart = _zp2(root.pickerTimeH) + ":" + _zp2(root.pickerTimeM)

        var result = ""
        if (datePart !== "" && timePart !== "") result = datePart + " " + timePart
        else if (datePart !== "") result = datePart
        else if (timePart !== "") {
            var now = new Date()
            result = now.getFullYear() + "-" + _zp2(now.getMonth()+1) + "-" + _zp2(now.getDate())
                     + " " + timePart
        }
        _patchTask(root.pickerTaskId, "dueDate", result)
        root.pickerTaskId = -1
    }

    // ── Delete keyboard handler ───────────────────────────────────────────────
    // Grabs focus when delete confirm opens; Enter = delete, Esc = cancel.
    // Both branches look the task's column up BEFORE mutating anything, then
    // hand focus back to that column's list — this Item itself is never a Tab
    // stop, so without this, confirming or cancelling by keyboard left focus
    // stranded on an invisible Item (UI/UX roadmap v3 Phase 21).
    Item {
        id: deleteKeyHandler
        Keys.onReturnPressed: function(ev) {
            if (root.delConfirmId >= 0) {
                const id  = root.delConfirmId
                const col = root._columnOf(id)
                ev.accepted = true
                const t = col >= 0 ? colRepeater.itemAt(col) : null
                if (t) t._removeCard(id)
                else   root._removeTask(id)
            }
        }
        Keys.onEscapePressed: function(ev) {
            if (root.delConfirmId >= 0) {
                const id  = root.delConfirmId
                const col = root._columnOf(id)
                root.delConfirmId = -1
                ev.accepted = true
                const t = col >= 0 ? colRepeater.itemAt(col) : null
                if (t) t.flick.forceActiveFocus()
            }
        }
    }

    onDelConfirmIdChanged: {
        if (delConfirmId >= 0) deleteKeyHandler.forceActiveFocus()
    }

    // ── Column defs ───────────────────────────────────────────────────────────
    readonly property var colDefs: [
        { idx: 0, label: "To Do"   },
        { idx: 1, label: "Ongoing" },
        { idx: 2, label: "Done"    }
    ]

    // ── Column layout ─────────────────────────────────────────────────────────
    component GroupChip: RimePressable {
        id: chip
        property string label: ""
        property bool on: false
        width: chipT.implicitWidth + 16; height: 20; radius: 10; hitMargin: 2
        Accessible.name: chip.label
        Accessible.role: Accessible.RadioButton
        Accessible.checked: chip.on
        Rectangle {
            anchors.fill: parent; radius: parent.radius
            color: chip.on ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.18)
                           : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, chip.hovered ? 0.10 : 0.05)
            Behavior on color { MotionColor { role: "state" } }
        }
        Text {
            id: chipT; anchors.centerIn: parent; text: chip.label; textFormat: Text.PlainText
            font.pixelSize: theme.typeCaption; font.weight: chip.on ? Font.DemiBold : Font.Normal
            color: chip.on ? Theme.active : Theme.textSecondary
        }
        RimeFocusRing { target: chip }
    }

    // Only with a source: which group is shown, what it says, and where the rest is.
    Item {
        id: sourceBar
        visible: root.src
        anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 8 }
        height: root.src ? 24 : 0

        Flickable {
            // 5 px round the chips, for the focus ring.
            anchors { left: parent.left; leftMargin: -5; verticalCenter: parent.verticalCenter }
            width: Math.min(contentWidth, sourceBar.width - sourceEnd.width - 7); height: 30
            contentWidth: groupRow.width + 10; clip: true
            boundsBehavior: Flickable.StopAtBounds
            Row {
                id: groupRow
                anchors.left: parent.left; anchors.leftMargin: 5
                y: 5; spacing: 6
                GroupChip { label: "All"; on: root._group === ""; onActivated: root._group = "" }
                Repeater {
                    model: TaskSource.groups
                    delegate: GroupChip {
                        required property var modelData
                        label: modelData.name; on: root._group === modelData.id
                        onActivated: root._group = modelData.id
                    }
                }
            }
        }
        Row {
            id: sourceEnd
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 8
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, sourceBar.width * 0.55)
                text: TaskSource.notice || TaskSource.message || (TaskSource.loaded ? "" : "Loading…")
                textFormat: Text.PlainText; elide: Text.ElideRight
                font.pixelSize: theme.typeCaption
                color: TaskSource.notice !== "" && TaskSource.failed ? Theme.danger : Theme.textSecondary
            }
            RimePressable {
                id: openAll
                visible: TaskSource.url !== ""
                anchors.verticalCenter: parent.verticalCenter
                width: 22; height: 22; radius: 6; hitMargin: 5
                Accessible.name: "Open all tasks in the browser"
                onActivated: { Qt.openUrlExternally(TaskSource.url); Popups.dashboardOpen = false }
                Rectangle { anchors.fill: parent; radius: parent.radius; color: openAll.stateLayer(); Behavior on color { MotionColor {} } }
                Text { anchors.centerIn: parent; text: "↗"; font.pixelSize: theme.fs(12); color: openAll.hovered ? Theme.textPrimary : Theme.textSecondary }
                RimeFocusRing { target: openAll }
            }
        }
    }

    Row {
        id: mainRow
        anchors.fill: parent
        anchors.topMargin: root.src ? 40 : 8
        spacing: 8

        Repeater {
            id: colRepeater
            model: root.colDefs

            delegate: Item {
                id: colItem
                required property var modelData

                readonly property int    cIdx:   modelData.idx
                readonly property string cLabel: modelData.label
                readonly property var    cTasks: {
                    var ci = cIdx
                    return root._tasks.filter(function(t) { return t.column === ci && (root._group === "" || t.group === root._group) })
                }

                property bool draftOpen: false

                // ── Keyboard (UI/UX roadmap v3 Phase 21) ─────────────────────────
                // This column's card list is ONE Tab stop; _curId is the highlighted
                // card's stable task id. -1 means "nothing highlighted" — 0 is a
                // REAL task id (root._nextId starts at 0), so 0 cannot double as the
                // empty sentinel the way it could look like it should.
                property int _curId: -1
                property alias flick: taskFlick

                function _idList() { return colItem.cTasks.map(function(t) { return t.id }) }
                function _stepCard(d) {
                    const list = colItem._idList()
                    if (list.length === 0) return
                    const i = list.indexOf(colItem._curId)
                    colItem._curId = i < 0 ? list[d > 0 ? 0 : list.length - 1]
                                           : list[Math.max(0, Math.min(list.length - 1, i + d))]
                }
                function _cardFor(id) {
                    for (let i = 0; i < taskRepeater.count; i++) {
                        const c = taskRepeater.itemAt(i)
                        if (c && c.taskData && c.taskData.id === id) return c
                    }
                    return null
                }
                // Moves a card to the adjacent column — exactly the call the card's
                // own ◀ / ▶ buttons make — and keeps it highlighted by handing that
                // column's list the focus. Ctrl+Left/Right and the buttons both call
                // this; it takes the id explicitly rather than reading _curId because
                // a card's buttons stay reachable (via card.open) even when a
                // DIFFERENT card is the column's highlighted one.
                function _moveCardTo(id, dir) {
                    const nc = colItem.cIdx + dir
                    if (nc < 0 || nc > 2 || root._locked(id)) return
                    root._moveTask(id, dir)
                    const target = colRepeater.itemAt(nc)
                    if (target) { target._curId = id; target.flick.forceActiveFocus() }
                }
                // Which id should take the highlight once `id` is gone — the next
                // card, or the previous if `id` was last (HistoryTab's removeEntry
                // pattern) — picked before the removal so onActiveFocusChanged never
                // has to guess afterwards.
                function _pickNextAfterRemoval(id) {
                    const list = colItem._idList()
                    const i = list.indexOf(id)
                    if (i < 0) return -1
                    return i + 1 < list.length ? list[i + 1] : (i > 0 ? list[i - 1] : -1)
                }
                function _removeCard(id) {
                    colItem._curId = colItem._pickNextAfterRemoval(id)
                    root._removeTask(id)
                    colItem.flick.forceActiveFocus()
                }

                width:  (mainRow.width - mainRow.spacing * 2) / 3
                height: parent.height

                // One level of box (UI/UX Phase 17): the column is a surface,
                // not a bordered box of bordered cards of bordered buttons.
                Rectangle {
                    anchors.fill: parent; radius: theme.radiusL
                    color:        Theme.surfaceRaised
                }

                Column {
                    anchors { fill: parent; margins: 10 }
                    spacing: 8

                    // Header
                    Item {
                        width: parent.width; height: 26

                        Row {
                            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                            spacing: 7
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: colItem.cLabel; color: Theme.textPrimary
                                font.pixelSize: theme.typeBodyStrong; font.weight: Font.DemiBold
                            }
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: cntT.implicitWidth + 10; height: 16; radius: 8
                                color: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.12)
                                Text {
                                    id: cntT; anchors.centerIn: parent
                                    text: colItem.cTasks.length
                                    color: Theme.active; font.pixelSize: theme.typeCaption; font.weight: Font.Bold
                                }
                            }
                        }

                        // Add (+) button — column-level, an ordinary Tab stop.
                        RimePressable {
                            id: addBtn
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            width: 22; height: 22; radius: 6; hitMargin: 5
                            Accessible.name: "Add task to " + colItem.cLabel
                            onActivated: { colItem.draftOpen = true; draftTimer.restart() }
                            Rectangle {
                                anchors.fill: parent; radius: parent.radius
                                color: addBtn.hovered
                                    ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.18)
                                    : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.05)
                                border.color: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.20)
                                border.width: 1
                                Behavior on color { MotionColor { role: "state" } }
                            }
                            Text { anchors.centerIn: parent; text: "+"; color: Theme.active; font.pixelSize: theme.fs(15) }
                            RimeFocusRing { target: addBtn }
                        }
                    }

                    Rectangle { width: parent.width; height: 1; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.07) }

                    Timer {
                        id: draftTimer; interval: 50
                        onTriggered: if (colItem.draftOpen) draftInput.forceActiveFocus()
                    }

                    // Content area
                    Item {
                        width:  parent.width
                        height: parent.height - 26 - 1 - parent.spacing * 2

                        // Draft card — slides in from top
                        Item {
                            id: draftWrap; z: 2; width: parent.width
                            height: colItem.draftOpen ? draftRect.implicitHeight + 6 : 0
                            clip:   true
                            Behavior on height { MotionMove { role: "surfaceEnterSmall" } }

                            Rectangle {
                                id: draftRect
                                anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 3 }
                                radius: 8
                                color: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.06)
                                border.color: draftInput.activeFocus
                                    ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.50)
                                    : Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.22)
                                border.width: 1
                                implicitHeight: draftInput.contentHeight + 24 + chipRoom
                                // Where the new task goes, when all groups are shown.
                                readonly property real chipRoom: root.src && root._group === "" && TaskSource.groups.length > 1 ? 26 : 0
                                Behavior on border.color { MotionColor { role: "state" } }

                                Text {
                                    anchors { left: parent.left; leftMargin: 10; verticalCenter: draftInput.verticalCenter }
                                    visible: draftInput.text === ""
                                    text: "Task title…"; color: Theme.textTertiary; font.pixelSize: theme.fs(12)
                                }

                                TextInput {
                                    id: draftInput
                                    activeFocusOnTab: colItem.draftOpen
                                    anchors { left: parent.left; right: parent.right; leftMargin: 10; rightMargin: 10; verticalCenter: parent.verticalCenter; verticalCenterOffset: -draftRect.chipRoom / 2 }
                                    color: Theme.text; font.pixelSize: theme.fs(12)
                                    wrapMode: TextInput.WordWrap
                                    selectionColor: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.35)

                                    function commit() {
                                        var t = text.trim()
                                        if (t !== "") root._addTask(colItem.cIdx, t)
                                        colItem.draftOpen = false; text = ""
                                        root.forceActiveFocus()
                                    }

                                    Keys.onReturnPressed: function(ev) { commit(); ev.accepted = true }
                                    // Tab goes through the groups: leaving the field would save the task.
                                    function nextGroup(d) {
                                        const g = TaskSource.groups, i = g.findIndex(x => x.id === root._newGroup)
                                        root._addGroup = g[(i + d + g.length) % g.length].id
                                        groupFlick.reveal()
                                    }
                                    Keys.onTabPressed:     function(ev) { ev.accepted = draftRect.chipRoom > 0; if (ev.accepted) nextGroup(1) }
                                    Keys.onBacktabPressed: function(ev) { ev.accepted = draftRect.chipRoom > 0; if (ev.accepted) nextGroup(-1) }
                                    Keys.onEscapePressed: function(ev) { colItem.draftOpen = false; text = ""; ev.accepted = true; root.forceActiveFocus() }
                                    onActiveFocusChanged: if (!activeFocus && colItem.draftOpen) commit()
                                }
                                Flickable {
                                    id: groupFlick
                                    visible: draftRect.chipRoom > 0
                                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 8; rightMargin: 8; bottomMargin: 7 }
                                    height: 20; clip: true
                                    contentWidth: draftGroups.width
                                    boundsBehavior: Flickable.StopAtBounds
                                    function reveal() {
                                        const c = draftChips.itemAt(TaskSource.groups.findIndex(x => x.id === root._newGroup))
                                        if (c) contentX = Math.max(0, Math.min(c.x + c.width / 2 - width / 2, contentWidth - width))
                                    }
                                    onVisibleChanged: if (visible) Qt.callLater(reveal)
                                    Row {
                                        id: draftGroups; spacing: 5
                                        Repeater {
                                            id: draftChips
                                            model: draftRect.chipRoom > 0 ? TaskSource.groups : []
                                            delegate: GroupChip {
                                                required property var modelData
                                                focusOnPress: false; activeFocusOnTab: false
                                                label: modelData.name; on: root._newGroup === modelData.id
                                                onActivated: root._addGroup = modelData.id
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Task list — ONE Tab stop for the whole column (UI/UX
                        // roadmap v3 Phase 21). Up/Down move the highlight, Return
                        // toggles the highlighted card's extra fields (what its own
                        // ▾/▴ does), Ctrl+Left/Right move it a column over, Delete
                        // starts its delete confirmation — the same calls the card's
                        // own buttons make. A column with no cards is not a Tab stop.
                        Flickable {
                            id: taskFlick
                            anchors.top:       draftWrap.bottom
                            // 3 px past the column on every side, the cards inset by
                            // the same 3: they sit where they did, and the clip
                            // leaves room for the highlighted card's ring.
                            anchors.left:      parent.left
                            anchors.right:     parent.right
                            anchors.leftMargin:  -3
                            anchors.rightMargin: -3
                            anchors.topMargin: (colItem.draftOpen ? 4 : 0) - 3
                            height:            parent.height - draftWrap.height - (colItem.draftOpen ? 4 : 0) + 6
                            contentWidth:      width
                            contentHeight:     taskCol.implicitHeight + 10
                            clip:              true
                            boundsBehavior:    Flickable.StopAtBounds

                            activeFocusOnTab: colItem.cTasks.length > 0
                            Accessible.role: Accessible.List
                            Accessible.name: colItem.cLabel
                            onActiveFocusChanged: if (activeFocus && colItem._idList().indexOf(colItem._curId) < 0) colItem._stepCard(1)
                            Keys.onPressed: function (event) {
                                InputModality.key(event)
                                if      (event.key === Qt.Key_Down) colItem._stepCard(1)
                                else if (event.key === Qt.Key_Up)   colItem._stepCard(-1)
                                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                    const c = colItem._cardFor(colItem._curId)
                                    if (c) c.primary()
                                } else if (event.key === Qt.Key_Left && (event.modifiers & Qt.ControlModifier)) {
                                    if (colItem._curId >= 0) colItem._moveCardTo(colItem._curId, -1)
                                } else if (event.key === Qt.Key_Right && (event.modifiers & Qt.ControlModifier)) {
                                    if (colItem._curId >= 0) colItem._moveCardTo(colItem._curId, 1)
                                } else if (event.key === Qt.Key_Delete) {
                                    const c = colItem._cardFor(colItem._curId)
                                    if (c) c.startDelete()
                                } else return
                                event.accepted = true
                                // Keep the highlighted card in view.
                                const r = colItem._cardFor(colItem._curId)
                                if (r) {
                                    const top = r.mapToItem(taskFlick.contentItem, 0, 0).y - 3
                                    const bot = top + r.height + 6
                                    if (top < taskFlick.contentY) taskFlick.contentY = Math.max(0, top)
                                    else if (bot > taskFlick.contentY + taskFlick.height)
                                        taskFlick.contentY = bot - taskFlick.height
                                }
                            }

                            Column {
                                id: taskCol
                                anchors.left: parent.left; anchors.leftMargin: 3; y: 3
                                width: parent.width - 6; spacing: 6

                                Repeater {
                                    id: taskRepeater
                                    model: colItem.cTasks
                                    delegate: TaskCard {
                                        required property var modelData
                                        width:    parent.width
                                        taskData: modelData
                                        colIdx:   colItem.cIdx
                                        col:      colItem
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ── Picker dim overlay ────────────────────────────────────────────────────
    Rectangle {
        anchors.fill: parent; z: 29
        visible: root.pickerTaskId >= 0
        color:   Qt.rgba(0, 0, 0, 0.35)
        MouseArea { anchors.fill: parent; onClicked: root.pickerTaskId = -1 }
    }

    // ── Date / time picker popup ──────────────────────────────────────────────
    Rectangle {
        id: datePicker
        z:              30
        anchors.centerIn: parent
        visible:        root.pickerTaskId >= 0

        width:  230
        height: pickerCol.implicitHeight + 24
        radius: theme.cornerRadius
        color: Qt.rgba(
            Math.min(1, Theme.background.r + 0.06),
            Math.min(1, Theme.background.g + 0.06),
            Math.min(1, Theme.background.b + 0.06), 0.98)
        border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.15); border.width: 1

        // Swallow clicks so they don't reach the dim overlay below
        MouseArea { anchors.fill: parent; onClicked: {} }

        // On the keyboard: a keyboard open lands on the day grid, Tab stays
        // inside (Done wraps to ‹, ‹ back to Done), Escape closes it.
        onVisibleChanged: if (visible && root._pickerByKey) Qt.callLater(function () { dayGrid.forceActiveFocus() })
        Keys.onEscapePressed: function (event) { root.pickerTaskId = -1; event.accepted = true }

        Column {
            id: pickerCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
            spacing: 8

            // ── Month nav ──────────────────────────────────────────────────────
            Item {
                width: parent.width; height: 22
                RimePressable {
                    id: prevMonthBtn
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                    width: 20; height: 20; hitMargin: 6
                    KeyNavigation.backtab: doneBtn
                    Accessible.name: "Previous month"
                    onActivated: {
                        if (root.pickerMonth === 0) { root.pickerMonth = 11; root.pickerYear-- }
                        else root.pickerMonth--
                    }
                    Text {
                        anchors.centerIn: parent
                        text: "‹"; font.pixelSize: theme.fs(17)
                        color: prevMonthBtn.hovered ? Theme.textPrimary : Theme.textTertiary
                        Behavior on color { MotionColor {} }
                    }
                    RimeFocusRing { target: prevMonthBtn }
                }
                Text {
                    anchors.centerIn: parent
                    text:  root._monthNames[root.pickerMonth].substring(0,3) + "  " + root.pickerYear
                    color: Theme.text; font.pixelSize: theme.fs(11); font.weight: Font.DemiBold
                }
                RimePressable {
                    id: nextMonthBtn
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    width: 20; height: 20; hitMargin: 6
                    Accessible.name: "Next month"
                    onActivated: {
                        if (root.pickerMonth === 11) { root.pickerMonth = 0; root.pickerYear++ }
                        else root.pickerMonth++
                    }
                    Text {
                        anchors.centerIn: parent
                        text: "›"; font.pixelSize: theme.fs(17)
                        color: nextMonthBtn.hovered ? Theme.textPrimary : Theme.textTertiary
                        Behavior on color { MotionColor {} }
                    }
                    RimeFocusRing { target: nextMonthBtn }
                }
            }

            // ── Day-of-week headers ────────────────────────────────────────────
            Item {
                width: parent.width; height: 14
                Row {
                    anchors.fill: parent
                    Repeater {
                        model: root._dowNames
                        delegate: Text {
                            width: Math.floor(parent.parent.width / 7)
                            horizontalAlignment: Text.AlignHCenter
                            text: modelData; font.pixelSize: theme.typeCaption; font.weight: Font.Bold
                            color: Theme.textTertiary
                        }
                    }
                }
            }

            // ── Day grid ──────────────────────────────────────────────────────
            Grid {
                id: dayGrid
                width: parent.width; columns: 7; rows: 6
                readonly property real cW: width / 7
                readonly property real cH: 24

                // ONE Tab stop, as a date picker is: Left/Right a day, Up/Down
                // a week (both cross into the next month), Page Up/Down a month,
                // Home/End the month's ends, Return is Done. Before a day is
                // chosen the ring sits on today (or the 1st) and nothing is
                // selected — Tabbing past the grid must not pick a date.
                activeFocusOnTab: true
                Accessible.role: Accessible.List
                Accessible.name: "Day"
                Accessible.description: root.pickerDay > 0
                    ? root.pickerDay + " " + root._monthNames[root.pickerMonth] + " " + root.pickerYear
                    : "No day chosen"
                readonly property int cursorDay: {
                    if (root.pickerDay > 0) return root.pickerDay
                    const now = new Date()
                    return now.getFullYear() === root.pickerYear && now.getMonth() === root.pickerMonth
                           ? now.getDate() : 1
                }
                function _goto(t) {
                    root.pickerYear  = t.getFullYear()
                    root.pickerMonth = t.getMonth()
                    root.pickerDay   = t.getDate()
                }
                Keys.onPressed: function (event) {
                    InputModality.key(event)
                    const dim = new Date(root.pickerYear, root.pickerMonth + 1, 0).getDate()
                    const d   = root.pickerDay > 0 ? root.pickerDay : dayGrid.cursorDay
                    const k   = event.key
                    const step = k === Qt.Key_Right ? 1 : k === Qt.Key_Left ? -1
                               : k === Qt.Key_Down  ? 7 : k === Qt.Key_Up   ? -7 : 0
                    if (step !== 0)
                        dayGrid._goto(new Date(root.pickerYear, root.pickerMonth,
                                               root.pickerDay > 0 ? d + step : d))
                    else if (k === Qt.Key_PageUp || k === Qt.Key_PageDown) {
                        const m = new Date(root.pickerYear, root.pickerMonth + (k === Qt.Key_PageDown ? 1 : -1), 1)
                        const mdim = new Date(m.getFullYear(), m.getMonth() + 1, 0).getDate()
                        dayGrid._goto(new Date(m.getFullYear(), m.getMonth(), Math.min(d, mdim)))
                    }
                    else if (k === Qt.Key_Home) root.pickerDay = 1
                    else if (k === Qt.Key_End)  root.pickerDay = dim
                    else if (k === Qt.Key_Return || k === Qt.Key_Enter) root._commitPicker()
                    else return
                    event.accepted = true
                }

                Repeater {
                    model: root.pickerDays
                    delegate: RimePressable {
                        id: dayBtn
                        required property var modelData
                        required property int index
                        width: dayGrid.cW; height: dayGrid.cH
                        radius: Math.min(dayGrid.cW, dayGrid.cH) / 2   // matches the circular hit target, for the focus ring
                        interactive: modelData.cur
                        // RimePressable dims a non-interactive control to 0.38 opacity
                        // (it means "disabled" there); here it just means "not this
                        // month", which the original always drew at full opacity —
                        // only the digit's colour dims. Cancelled so the look doesn't
                        // change. Packed 7-wide, so no hitMargin — an enlarged hit
                        // area here would just steal clicks from the next cell.
                        opacity: 1
                        activeFocusOnTab: false     // the grid is the one stop
                        Accessible.name: modelData.cur ? ("" + modelData.n) : ""
                        onActivated: root.pickerDay = modelData.n

                        readonly property bool isSel: modelData.cur && modelData.n === root.pickerDay
                        readonly property bool isNow: {
                            var n = new Date()
                            return modelData.cur &&
                                   modelData.n   === n.getDate() &&
                                   root.pickerMonth === n.getMonth() &&
                                   root.pickerYear  === n.getFullYear()
                        }

                        Rectangle {
                            anchors.centerIn: parent
                            width: Math.min(dayGrid.cW, dayGrid.cH) - 2; height: width; radius: width / 2
                            color: dayBtn.isSel
                                ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.82)
                                : dayBtn.isNow ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.12)
                                        : dayBtn.hovered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08) : "transparent"
                            border.color: dayBtn.isNow && !dayBtn.isSel ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.35) : "transparent"
                            border.width: 1
                            Behavior on color { MotionColor { role: "state" } }

                            Text {
                                anchors.centerIn: parent
                                text: dayBtn.modelData.n
                                font.pixelSize: theme.typeCaption; font.weight: dayBtn.isSel ? Font.Bold : Font.Normal
                                color: dayBtn.isSel ? Theme.background
                                    : dayBtn.modelData.cur ? Theme.textPrimary : Theme.textTertiary
                            }
                        }
                        Rectangle {
                            anchors.centerIn: parent
                            width: Math.min(dayGrid.cW, dayGrid.cH) + 2; height: width; radius: width / 2
                            color: "transparent"; border.width: 2; border.color: Theme.accentText
                            visible: dayGrid.activeFocus && dayBtn.modelData.cur && dayBtn.modelData.n === dayGrid.cursorDay && InputModality.keyboard
                        }
                    }
                }
            }

            Rectangle { width: parent.width; height: 1; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08) }

            // ── Time row ──────────────────────────────────────────────────────
            Item {
                width: parent.width; height: timeInner.implicitHeight

                Row {
                    id: timeInner
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 10

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "󰀠"; font.pixelSize: theme.fs(13); color: Theme.iconDefault
                    }

                    // Controls when time is set
                    Row {
                        spacing: 4; visible: root.pickerHasTime
                        anchors.verticalCenter: parent.verticalCenter

                        // ── Hour col ──────────────────────────────────────────
                        Column {
                            spacing: 2; anchors.verticalCenter: parent.verticalCenter
                            RimePressable {
                                id: hourUpBtn
                                width: 26; height: 18; radius: 4; hitMargin: 7   // 32 px: the digit box between ▲ and ▼ takes no clicks
                                Accessible.name: "Increase hour"
                                onActivated: root.pickerTimeH = (root.pickerTimeH + 1) % 24
                                Rectangle {
                                    anchors.fill: parent; radius: parent.radius
                                    color: hourUpBtn.hovered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.05)
                                    border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.10); border.width: 1
                                    Behavior on color { MotionColor {} }
                                }
                                Text { anchors.centerIn: parent; text: "▲"; font.pixelSize: theme.fs(7); color: Theme.textSecondary }
                                RimeFocusRing { target: hourUpBtn }
                            }
                            Rectangle {
                                width: 26; height: 24; radius: 4
                                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.07); border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.10); border.width: 1
                                Text {
                                    anchors.centerIn: parent
                                    text: root._zp2(root.pickerTimeH)
                                    font.pixelSize: theme.fs(13); font.family: "JetBrains Mono"; font.weight: Font.Bold
                                    color: Theme.active
                                }
                            }
                            RimePressable {
                                id: hourDownBtn
                                width: 26; height: 18; radius: 4; hitMargin: 7
                                Accessible.name: "Decrease hour"
                                onActivated: root.pickerTimeH = (root.pickerTimeH + 23) % 24
                                Rectangle {
                                    anchors.fill: parent; radius: parent.radius
                                    color: hourDownBtn.hovered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.05)
                                    border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.10); border.width: 1
                                    Behavior on color { MotionColor {} }
                                }
                                Text { anchors.centerIn: parent; text: "▼"; font.pixelSize: theme.fs(7); color: Theme.textSecondary }
                                RimeFocusRing { target: hourDownBtn }
                            }
                        }

                        Text { anchors.verticalCenter: parent.verticalCenter; text: ":"; font.pixelSize: theme.fs(15); font.weight: Font.Bold; color: Theme.text }

                        // ── Minute col ────────────────────────────────────────
                        Column {
                            spacing: 2; anchors.verticalCenter: parent.verticalCenter
                            RimePressable {
                                id: minUpBtn
                                width: 26; height: 18; radius: 4; hitMargin: 7
                                Accessible.name: "Increase minute"
                                onActivated: root.pickerTimeM = (root.pickerTimeM + 5) % 60
                                Rectangle {
                                    anchors.fill: parent; radius: parent.radius
                                    color: minUpBtn.hovered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.05)
                                    border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.10); border.width: 1
                                    Behavior on color { MotionColor {} }
                                }
                                Text { anchors.centerIn: parent; text: "▲"; font.pixelSize: theme.fs(7); color: Theme.textSecondary }
                                RimeFocusRing { target: minUpBtn }
                            }
                            Rectangle {
                                width: 26; height: 24; radius: 4
                                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.07); border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.10); border.width: 1
                                Text {
                                    anchors.centerIn: parent
                                    text: root._zp2(root.pickerTimeM)
                                    font.pixelSize: theme.fs(13); font.family: "JetBrains Mono"; font.weight: Font.Bold
                                    color: Theme.active
                                }
                            }
                            RimePressable {
                                id: minDownBtn
                                width: 26; height: 18; radius: 4; hitMargin: 7
                                Accessible.name: "Decrease minute"
                                onActivated: root.pickerTimeM = (root.pickerTimeM + 55) % 60
                                Rectangle {
                                    anchors.fill: parent; radius: parent.radius
                                    color: minDownBtn.hovered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.05)
                                    border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.10); border.width: 1
                                    Behavior on color { MotionColor {} }
                                }
                                Text { anchors.centerIn: parent; text: "▼"; font.pixelSize: theme.fs(7); color: Theme.textSecondary }
                                RimeFocusRing { target: minDownBtn }
                            }
                        }

                        // Clear time ✕
                        RimePressable {
                            id: clearTimeBtn
                            anchors.verticalCenter: parent.verticalCenter
                            // 28 px: at 5 its margin just meets the minute ▲'s corner
                            width: 18; height: 18; radius: 9; hitMargin: 5
                            Accessible.name: "Remove time"
                            onActivated: root.pickerHasTime = false
                            Rectangle {
                                anchors.fill: parent; radius: parent.radius
                                color: clearTimeBtn.hovered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.14) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.05)
                                Behavior on color { MotionColor {} }
                            }
                            Text { anchors.centerIn: parent; text: "󰅖"; font.pixelSize: theme.fs(11); color: Theme.textSecondary }
                            RimeFocusRing { target: clearTimeBtn }
                        }
                    }

                    // "Add time" pill (shown when no time set)
                    RimePressable {
                        id: addTimeBtn
                        visible: !root.pickerHasTime
                        anchors.verticalCenter: parent.verticalCenter
                        width: addTL.implicitWidth + 18; height: 24; radius: 12; hitMargin: 4
                        Accessible.name: "Add time"
                        onActivated: { root.pickerHasTime = true; root.pickerTimeH = 12; root.pickerTimeM = 0 }
                        Rectangle {
                            anchors.fill: parent; radius: parent.radius
                            color: addTimeBtn.hovered
                                ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.15)
                                : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)
                            border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.10); border.width: 1
                            Behavior on color { MotionColor {} }
                        }
                        Text {
                            id: addTL; anchors.centerIn: parent
                            text: "Add time"; font.pixelSize: theme.typeCaption
                            color: addTimeBtn.hovered ? Theme.active : Theme.textSecondary
                            Behavior on color { MotionColor {} }
                        }
                        RimeFocusRing { target: addTimeBtn }
                    }
                }
            }

            Rectangle { width: parent.width; height: 1; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08) }

            // ── Clear / Done ───────────────────────────────────────────────────
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 10; bottomPadding: 0

                RimePressable {
                    id: pickerClearBtn
                    width: 86; height: 28; radius: 8; hitMargin: 2
                    Accessible.name: "Clear due date"
                    onActivated: { root._patchTask(root.pickerTaskId, "dueDate", ""); root.pickerTaskId = -1 }
                    Rectangle {
                        anchors.fill: parent; radius: parent.radius
                        color: pickerClearBtn.hovered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.10) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.05)
                        border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.10); border.width: 1
                        Behavior on color { MotionColor {} }
                    }
                    Text { anchors.centerIn: parent; text: "Clear"; font.pixelSize: theme.fs(11); color: Theme.textSecondary }
                    RimeFocusRing { target: pickerClearBtn }
                }

                RimePressable {
                    id: doneBtn
                    width: 86; height: 28; radius: 8; hitMargin: 2
                    KeyNavigation.tab: prevMonthBtn
                    Accessible.name: "Save due date"
                    onActivated: root._commitPicker()
                    Rectangle {
                        anchors.fill: parent; radius: parent.radius
                        color: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, doneBtn.hovered ? 0.28 : 0.16)
                        border.color: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.38); border.width: 1
                        Behavior on color { MotionColor {} }
                    }
                    Text {
                        anchors.centerIn: parent; text: "Done"
                        font.pixelSize: theme.fs(11); font.weight: Font.Medium; color: Theme.active
                    }
                    RimeFocusRing { target: doneBtn }
                }
            }
        }
    }

    // ── TaskCard ──────────────────────────────────────────────────────────────
    component TaskCard: Item {
        id: card

        property var taskData
        property int colIdx
        // The enclosing column delegate (UI/UX roadmap v3 Phase 21) — passed in
        // rather than looked up by id, since this component is defined at file
        // scope and has no id-scope access to "colItem" from inside its own body.
        property Item col: null

        readonly property bool showExtra: !!root._expanded[card.taskData.id]
        property real xEntry:    0
        property real dragX:     0

        readonly property bool isDelConfirm: root.delConfirmId === taskData.id

        // Highlighted by the keyboard: its buttons join the Tab order. "open"
        // covers the one inline panel a card has (its extra fields) — mirrors
        // WifiTab's netRow.keyed / netRow.open.
        readonly property bool keyed: card.col !== null && card.col._curId === card.taskData.id
        readonly property bool open:  card.showExtra

        Accessible.role: Accessible.ListItem
        Accessible.name: card.taskData.title

        // What Return on the column list does, and what the ▾/▴ button does —
        // there is no "click the card body" handler today, so the expand
        // chevron is the only existing analogue of "clicking its body".
        function primary() { root._setExpanded(card.taskData.id, !card.showExtra) }
        // What the ✕ delete button does; Delete on the column list too.
        function startDelete() { if (!card.locked) root.delConfirmId = card.taskData.id }
        // Only with a source: somebody else has it, it has a name there, and a word on how it stands.
        readonly property bool   locked: !!card.taskData.locked
        readonly property string tag: [card.taskData.tag || "", root.src && root._group === "" ? root._groupName(card.taskData.group) : ""].filter(x => x !== "").join("  ·  ")
        readonly property string note: card.taskData.note || ""
        readonly property string removal: root.src ? TaskSource.removeLabel : ""
        readonly property string say:  card.taskData.say || ""
        // Where a keyboard-opened date picker hands focus back.
        function focusDue() { dueBtn.forceActiveFocus() }
        function focusControl(what, arg) {
            if (what === "urgency") { const b = urgRepeater.itemAt(arg); if (b) b.forceActiveFocus() }
            else if (what === "title") titleInput.forceActiveFocus()
            else dueBtn.forceActiveFocus()
        }

        height: cardBg.implicitHeight + 2

        transform: [
            Translate { x: card.dragX + card.xEntry },
            // Tilt: the card leans a little toward where it is being dragged.
            // Bound straight to dragX, with no animation of its own: while the
            // pointer owns the drag the lean follows the finger, and on release
            // it settles back with dragX's own return (snapAnim), so the two can
            // never disagree. It used to sit on an underdamped spring and wobble.
            Rotation {
                origin.x: card.width / 2; origin.y: card.height / 2
                axis { x: 0; y: 1; z: 0 }
                angle: (card.dragX / 65.0) * -5
            }
        ]

        // Lift: the card compresses slightly while it is held, on the press
        // tokens so grabbing it answers as fast as pressing a button does.
        scale: dragHandler.active ? 0.97 : 1.0
        Behavior on scale {
            MotionMove {
                role:  dragHandler.active ? "pressIn" : "pressOut"
                curve: Motion.fastSpatial
            }
        }

        // Column jumps and reflow glide rather than teleport — as a stack
        // settles, without the overshoot the old underdamped springs had.
        Behavior on x { MotionMove { role: "notificationShift" } }
        Behavior on y { MotionMove { role: "notificationShift" } }

        // ── Entry animation ────────────────────────────────────────────────────
        // New cards: no x offset (draft gives enough visual feedback).
        // Moved cards: appear at ±36px in move direction, spring to 0.
        Component.onCompleted: {
            var id = card.taskData.id
            if (root._newCardIds[id]) {
                delete root._newCardIds[id]
                // No extra animation — draft open/close is the creation affordance
            } else if (root._entryDirections[id] !== undefined) {
                var dir = root._entryDirections[id]
                delete root._entryDirections[id]
                // dir=1 (moved right) → the card arrives from the left of its
                // new place; dir=-1 from the right. No offset under Reduce Motion.
                card.xEntry = dir * Motion.travel(24)
                xSpringAnim.restart()
            }
        }

        // Settle into place, decelerating — the arrival of a moved card.
        NumberAnimation {
            id: xSpringAnim
            target:   card; property: "xEntry"; to: 0
            duration: Motion.surfaceEnterSmall
            easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel
        }

        // ── Swipe to move ─────────────────────────────────────────────────────
        DragHandler {
            id: dragHandler
            target: null
            enabled: !card.locked
            xAxis.enabled: true; yAxis.enabled: false; dragThreshold: 12
            
            onActiveChanged: {
                root._drags = Math.max(0, root._drags + (active ? 1 : -1))
                if (!active) {
                    var d = card.dragX; snapAnim.start()
                    var dir = d > 0 ? 1 : -1
                    if (Math.abs(d) > 50 && card.colIdx + dir >= 0 && card.colIdx + dir <= 2)
                        root._moveTask(card.taskData.id, dir)
                }
            }
            onTranslationChanged: {
                if (active) card.dragX = Math.max(-65, Math.min(65, translation.x))
            }
        }

        // Release: the card returns from wherever the pointer let go of it,
        // decelerating into place. (It used to snap back on an elastic curve
        // and wobble; Rime's physics is continuity, not bounce.)
        NumberAnimation {
            id: snapAnim; target: card; property: "dragX"; to: 0
            duration: Motion.selection
            easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.fastSpatial
        }

        // Dynamic Glow: stronger, smoother color tinting
        readonly property real dragAmt:  Math.abs(dragX) / 65.0
        readonly property color dragTint: {
            if (dragX >  2) return Qt.rgba(Theme.success.r, Theme.success.g, Theme.success.b, dragAmt * 0.35)
            if (dragX < -2) return Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, dragAmt * 0.35)
            return "transparent"
        }

        // ── Card body ─────────────────────────────────────────────────────────
        // Urgency is the chip's alone (UI/UX Phase 17): the border said it too,
        // and so did the colour of the ✕. One hairline for every card.
        Rectangle {
            id: cardBg
            width: parent.width; radius: theme.radiusM
            color: Theme.surfaceOverlay
            border.color: Theme.outlineSoft
            border.width: 1
            implicitHeight: body.implicitHeight + 18

            // Keyboard highlight ring — cardBg has no clip: true, so an outset
            // ring (like WifiTab's) is safe here; nothing crops it.
            Rectangle {
                anchors.fill: parent; anchors.margins: -3
                radius: cardBg.radius + 3
                color: "transparent"; border.width: 2; border.color: Theme.accentText
                visible: card.keyed && card.col !== null && card.col.flick.activeFocus && InputModality.keyboard
            }

            // Drag direction tint
            Rectangle {
                anchors.fill: parent; radius: parent.radius; color: card.dragTint
                Behavior on color { MotionColor { role: "state" } }
            }

            Column {
                id: body
                anchors { left: parent.left; right: parent.right; leftMargin: 10; rightMargin: 10; top: parent.top; topMargin: 9 }
                spacing: 6

                Text {
                    visible: card.tag !== ""
                    width: parent.width; text: card.tag; textFormat: Text.PlainText; elide: Text.ElideRight
                    font.pixelSize: theme.typeCaption; color: Theme.textTertiary
                }

                // Title (inline edit). Not an unconditional Tab stop (rule of thumb
                // elsewhere in this pass is "raw TextInputs get activeFocusOnTab:
                // true") — it is always rendered, so that would make every card in
                // every column its own Tab stop and defeat "one Tab stop per
                // column". Gated like the card's other buttons instead.
                TextInput {
                    id: titleInput
                    width: parent.width
                    activeFocusOnTab: card.keyed || card.open
                    text:           card.taskData.title
                    readOnly:       card.locked
                    readonly property bool untouched: text === card.taskData.title
                    onActiveFocusChanged: if (activeFocus && !readOnly) root._field = titleInput; else if (root._field === titleInput) root._field = null
                    color:          Theme.text; font.pixelSize: theme.fs(12); font.weight: Font.Medium
                    wrapMode:       TextInput.WordWrap
                    selectionColor: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.35)
                    onEditingFinished: {
                        var t = text.trim()
                        if (t === "" || t === card.taskData.title) return
                        if (titleInput.activeFocus) root._refocus(card.taskData.id, "title")
                        root._patchTask(card.taskData.id, "title", t)
                    }
                }

                // Badges row
                Row {
                    visible: card.taskData.urgency !== "" || (card.taskData.dueDate || "") !== ""
                    spacing: 6
                    Rectangle {
                        visible: card.taskData.urgency !== ""
                        anchors.verticalCenter: parent.verticalCenter
                        width: urgL.implicitWidth + 12; height: 18; radius: height / 2
                        readonly property color tone: root._urgColor(card.taskData.urgency)
                        color: Qt.rgba(tone.r, tone.g, tone.b, 0.16)
                        Text { id: urgL; anchors.centerIn: parent; text: root._urgLabel(card.taskData.urgency); font.pixelSize: theme.typeCaption; font.weight: Font.DemiBold; color: parent.tone }
                    }
                    Row {
                        visible: (card.taskData.dueDate || "") !== ""
                        anchors.verticalCenter: parent.verticalCenter; spacing: 3
                        Text { text: "󰃭"; font.pixelSize: theme.fs(11); color: Theme.iconDefault; anchors.verticalCenter: parent.verticalCenter }
                        Text { text: root._formatDue(card.taskData.dueDate || ""); font.pixelSize: theme.typeCaption; color: Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                    }
                }

                Text {
                    visible: card.note !== ""
                    width: parent.width; text: card.note; textFormat: Text.PlainText
                    wrapMode: Text.Wrap; maximumLineCount: card.showExtra ? 12 : 2; elide: Text.ElideRight
                    font.pixelSize: theme.typeCaption
                    color: card.taskData.tone === "warning" ? Theme.warning : Theme.textSecondary
                }

                // Expandable extra fields
                Column {
                    visible: card.showExtra; width: parent.width; spacing: 6

                    // Urgency picker
                    Row {
                        spacing: 5
                        visible: !card.locked
                        Text { visible: urgRepeater.count < 5; anchors.verticalCenter: parent.verticalCenter; text: "Urgency"; font.pixelSize: theme.typeCaption; color: Theme.textSecondary }
                        Repeater {
                            id: urgRepeater
                            model: root.src ? [""].concat(TaskSource.urgencies) : ["", "low", "medium", "high"]
                            delegate: RimePressable {
                                id: urgBtn
                                required property string modelData
                                required property int index
                                property bool sel: card.taskData.urgency === modelData
                                width: uT.implicitWidth + 12; height: 17; radius: 9
                                hitMargin: 2   // Row spacing is 5 — a full ~7px margin would overlap the next chip
                                activeFocusOnTab: card.keyed || card.open
                                Accessible.name: "Urgency " + (modelData === "" ? "None" : modelData)
                                // Refocus first: the patch rebuilds the cards
                                // synchronously, and this handler's context dies
                                // with this chip (root reads undefined after it).
                                onActivated: {
                                    if (urgBtn.focusVisible) root._refocus(card.taskData.id, "urgency", index)
                                    root._patchTask(card.taskData.id, "urgency", modelData)
                                }
                                Rectangle {
                                    anchors.fill: parent; radius: parent.radius
                                    color: urgBtn.sel ? (urgBtn.modelData === "" ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.15) : root._urgColor(urgBtn.modelData))
                                               : (urgBtn.hovered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.10) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.05))
                                    border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, urgBtn.sel ? 0.20 : 0.08); border.width: 1
                                    Behavior on color { MotionColor { role: "state" } }
                                }
                                Text {
                                    id: uT; anchors.centerIn: parent; font.pixelSize: theme.typeCaption
                                    text: urgBtn.modelData === "" ? "None" : urgBtn.modelData.charAt(0).toUpperCase() + urgBtn.modelData.slice(1)
                                    color: (urgBtn.sel && urgBtn.modelData !== "") ? Theme.fixedDark : Theme.textSecondary
                                }
                                RimeFocusRing { target: urgBtn }
                            }
                        }
                    }

                    // Due date button row
                    Row {
                        spacing: 6
                        visible: !card.locked
                        Text { anchors.verticalCenter: parent.verticalCenter; text: "Due"; font.pixelSize: theme.typeCaption; color: Theme.textSecondary }

                        RimePressable {
                            id: dueBtn
                            anchors.verticalCenter: parent.verticalCenter
                            width:  dueLbl.implicitWidth + 20; height: 20; radius: 10
                            hitMargin: 3   // Row spacing to the clear ✕ is 6
                            activeFocusOnTab: card.keyed || card.open
                            Accessible.name: (card.taskData.dueDate || "") !== "" ? "Change due date, " + root._formatDue(card.taskData.dueDate) : "Set due date"
                            onActivated: { root._pickerByKey = dueBtn.focusVisible; root._openPicker(card.taskData.id) }
                            Rectangle {
                                anchors.fill: parent; radius: parent.radius
                                color: dueBtn.hovered
                                    ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.15)
                                    : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.07)
                                border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12); border.width: 1
                                Behavior on color { MotionColor {} }
                            }
                            Text {
                                id: dueLbl; anchors.centerIn: parent; font.pixelSize: theme.typeCaption
                                text:  (card.taskData.dueDate || "") !== "" ? root._formatDue(card.taskData.dueDate) : "Set due date"
                                color: (card.taskData.dueDate || "") !== "" ? Theme.active : Theme.textSecondary
                                Behavior on color { MotionColor { role: "state" } }
                            }
                            RimeFocusRing { target: dueBtn }
                        }

                        // Clear ✕
                        RimePressable {
                            id: clrDueBtn
                            visible: (card.taskData.dueDate || "") !== ""
                            anchors.verticalCenter: parent.verticalCenter
                            width: 16; height: 16; radius: 8; hitMargin: 5   // 26 px; 6 px from Due
                            activeFocusOnTab: card.keyed || card.open
                            Accessible.name: "Clear due date"
                            onActivated: {
                                if (clrDueBtn.focusVisible) root._refocus(card.taskData.id, "due")   // this button goes
                                root._patchTask(card.taskData.id, "dueDate", "")
                            }
                            Rectangle {
                                anchors.fill: parent; radius: parent.radius
                                color: clrDueBtn.hovered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.05)
                                Behavior on color { MotionColor { role: "state" } }
                            }
                            Text { anchors.centerIn: parent; text: "󰅖"; font.pixelSize: theme.fs(11); color: Theme.textSecondary }
                            RimeFocusRing { target: clrDueBtn }
                        }
                    }

                    // Only with a source: a word about the task, then what it says itself,
                    // which can be long.
                    Rectangle {
                        visible: card.say !== ""
                        width: parent.width; height: sayInput.contentHeight + 12; radius: 8
                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.05)
                        border.width: 1
                        border.color: sayInput.activeFocus ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.50) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
                        Text {
                            anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                            visible: sayInput.text === ""; text: card.say + "…"; textFormat: Text.PlainText
                            font.pixelSize: theme.fs(11); color: Theme.textTertiary
                        }
                        TextInput {
                            id: sayInput
                            readonly property bool untouched: text === ""
                            anchors { left: parent.left; right: parent.right; leftMargin: 8; rightMargin: 8; verticalCenter: parent.verticalCenter }
                            activeFocusOnTab: card.keyed || card.open
                            Accessible.name: card.say
                            color: Theme.text; font.pixelSize: theme.fs(11); wrapMode: TextInput.Wrap
                            selectionColor: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.35)
                            onActiveFocusChanged: if (activeFocus) root._field = sayInput; else if (root._field === sayInput) root._field = null
                            Keys.onReturnPressed: function (ev) {
                                ev.accepted = true
                                const words = text.trim()
                                if (words === "") return
                                text = ""
                                TaskSource.change({ do: "say", id: card.taskData.ref, text: words })
                                if (card.col) card.col.flick.forceActiveFocus()
                            }
                            Keys.onEscapePressed: function (ev) { ev.accepted = true; text = ""; if (card.col) card.col.flick.forceActiveFocus() }
                        }
                    }
                    Text {
                        visible: root.src && text !== ""
                        width: parent.width; wrapMode: Text.Wrap; textFormat: Text.PlainText
                        maximumLineCount: 30; elide: Text.ElideRight
                        text: [card.taskData.locked || "", TaskSource.details[card.taskData.ref] || ""].filter(x => x !== "").join("\n\n")
                        font.pixelSize: theme.typeCaption; color: Theme.textSecondary
                    }
                }

                // Action bar
                Item {
                    width: parent.width; height: 22

                    // ▾/▴ extra fields — isolated from other buttons, full hitMargin.
                    RimePressable {
                        id: expandBtn
                        anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                        width: 20; height: 20; radius: 5; hitMargin: 6
                        activeFocusOnTab: card.keyed || card.open
                        Accessible.name: card.showExtra ? "Collapse task details" : "Expand task details"
                        onActivated: card.primary()
                        Rectangle {
                            anchors.fill: parent; radius: parent.radius
                            color: expandBtn.stateLayer()
                            Behavior on color { MotionColor {} }
                        }
                        Text { anchors.centerIn: parent; text: card.showExtra ? "▴" : "▾"; font.pixelSize: theme.fs(9); color: expandBtn.hovered ? Theme.textPrimary : Theme.textTertiary }
                        RimeFocusRing { target: expandBtn }
                    }

                    Row {
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        // 12 px apart so each 20 px button can take a 32 px
                        // target (hitMargin 6) without reaching its neighbour's
                        // (UI/UX Phase 21; they were 4 apart and 24 px).
                        spacing: 12

                        // ↗ the task where it is kept
                        RimePressable {
                            id: webBtn
                            visible: (card.taskData.url || "") !== ""
                            width: 20; height: 20; radius: 5; hitMargin: 6
                            activeFocusOnTab: card.keyed || card.open
                            Accessible.name: "Open task in the browser"
                            onActivated: { Qt.openUrlExternally(card.taskData.url); Popups.dashboardOpen = false }
                            Rectangle { anchors.fill: parent; radius: parent.radius; color: webBtn.stateLayer(); Behavior on color { MotionColor {} } }
                            Text { anchors.centerIn: parent; text: "↗"; font.pixelSize: theme.fs(10); color: webBtn.hovered ? Theme.textPrimary : Theme.textSecondary }
                            RimeFocusRing { target: webBtn }
                        }
                        // ← left
                        RimePressable {
                            id: leftBtn
                            visible: card.colIdx > 0 && !card.locked
                            width: 20; height: 20; radius: 5; hitMargin: 6
                            activeFocusOnTab: card.keyed || card.open
                            Accessible.name: "Move task left"
                            onActivated: card.col._moveCardTo(card.taskData.id, -1)
                            Rectangle {
                                anchors.fill: parent; radius: parent.radius
                                color: leftBtn.stateLayer()
                                Behavior on color { MotionColor {} }
                            }
                            Text { anchors.centerIn: parent; text: "←"; font.pixelSize: theme.fs(10); color: leftBtn.hovered ? Theme.textPrimary : Theme.textSecondary }
                            RimeFocusRing { target: leftBtn }
                        }

                        // → right
                        RimePressable {
                            id: rightBtn
                            visible: card.colIdx < 2 && !card.locked
                            width: 20; height: 20; radius: 5; hitMargin: 6
                            activeFocusOnTab: card.keyed || card.open
                            Accessible.name: "Move task right"
                            onActivated: card.col._moveCardTo(card.taskData.id, 1)
                            Rectangle {
                                anchors.fill: parent; radius: parent.radius
                                color: rightBtn.stateLayer()
                                Behavior on color { MotionColor {} }
                            }
                            Text { anchors.centerIn: parent; text: "→"; font.pixelSize: theme.fs(10); color: rightBtn.hovered ? Theme.textPrimary : Theme.textSecondary }
                            RimeFocusRing { target: rightBtn }
                        }

                        // ✕ delete — opens the confirmation overlay below.
                        RimePressable {
                            id: delBtn
                            visible: !card.locked
                            width: 20; height: 20; radius: 5; hitMargin: 6
                            activeFocusOnTab: card.keyed || card.open
                            Accessible.name: card.removal || "Delete task"
                            onActivated: card.startDelete()
                            Rectangle {
                                anchors.fill: parent; radius: parent.radius
                                color: delBtn.hovered ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.16) : "transparent"
                                Behavior on color { MotionColor {} }
                            }
                            Text {
                                anchors.centerIn: parent; text: "󰅖"; font.pixelSize: theme.fs(12)
                                color: delBtn.hovered ? Theme.danger : Theme.textSecondary
                                Behavior on color { MotionColor {} }
                            }
                            RimeFocusRing { target: delBtn }
                        }
                    }
                }
            }

            // ── Delete confirmation overlay ────────────────────────────────────
            Rectangle {
                anchors.fill: parent; radius: parent.radius
                visible: card.isDelConfirm
                color: Qt.rgba(
                    Math.min(1, Theme.background.r + 0.05),
                    Math.min(1, Theme.background.g + 0.05),
                    Math.min(1, Theme.background.b + 0.05), 0.96)

                Column {
                    anchors.centerIn: parent; spacing: 10
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: card.removal !== "" ? card.removal + "?" : "Delete task?"; color: Theme.text; font.pixelSize: theme.fs(12); font.weight: Font.Medium
                    }
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter; spacing: 8
                        // Only visible while this overlay is showing, so — like
                        // WifiTab's own Forget-confirm Cancel/Forget — an ordinary
                        // Tab stop rather than gated on card.keyed || card.open.
                        RimePressable {
                            id: cancelDelBtn
                            width: 64; height: 24; radius: 6; hitMargin: 4
                            Accessible.name: "Keep task"
                            // Returns focus to the button that opened this overlay,
                            // not the column list — mirrors WifiTab's Cancel-forget.
                            onActivated: { root.delConfirmId = -1; delBtn.forceActiveFocus() }
                            Rectangle {
                                anchors.fill: parent; radius: parent.radius
                                color: cancelDelBtn.hovered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.10) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.05)
                                border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.10); border.width: 1
                                Behavior on color { MotionColor {} }
                            }
                            Text { anchors.centerIn: parent; text: card.removal !== "" ? "Keep" : "Cancel"; font.pixelSize: theme.fs(11); color: Theme.textSecondary }
                            RimeFocusRing { target: cancelDelBtn }
                        }
                        RimePressable {
                            id: confirmDelBtn
                            width: Math.max(64, delT.implicitWidth + 20); height: 24; radius: 6; hitMargin: 4
                            Accessible.name: card.removal || "Delete task permanently"
                            // Removes the card that owns this very button — hands
                            // focus back to the column list, per rule 6.
                            onActivated: card.col._removeCard(card.taskData.id)
                            Rectangle {
                                anchors.fill: parent; radius: parent.radius
                                color: confirmDelBtn.hovered ? Theme.dangerFillHover : Theme.dangerFill
                                Behavior on color { MotionColor {} }
                            }
                            Text { id: delT; anchors.centerIn: parent; text: card.removal || "Delete"; font.pixelSize: theme.fs(11); font.weight: Font.Bold; color: Theme.fixedLight }
                            RimeFocusRing { target: confirmDelBtn }
                        }
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "↵ confirm · ⎋ cancel"; font.pixelSize: theme.typeCaption
                        color: Theme.textTertiary
                    }
                }
            }
        }
    }
}
