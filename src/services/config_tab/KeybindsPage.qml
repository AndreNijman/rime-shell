import QtQuick
import QtQuick.Controls
import "../"
import "../../"
import "../../components"
import "../../components/config"
import "../../components/controls"
import "../../components/config/settings-semantics.js" as Semantics

// Config → Keybinds
//
// THIS PAGE STAGES. Every other page's lifecycle is declared in one line at the
// top of it; this one has its own Flickable rather than a CfgScroll, so it
// places the CfgLifecycle itself.
//
// The draft lives in KeybindService, not here — see the comment there. A page
// that owned it lost it every time the settings window was rebuilt.
Item {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }   // P1-040: this output's sizes


    // ── Capture state ─────────────────────────────────────────────────────────
    property string _capturing: ""
    readonly property bool anyCapturing: _capturing !== ""

    // Keep KeybindService in sync so external handlers can observe it.
    // In ShellState / Popups, watch KeybindService.isCapturing and dispatch:
    //   true  →  hyprctl dispatch submap, clean
    //   false →  hyprctl dispatch submap, reset
    onAnyCapturingChanged: KeybindService.isCapturing = anyCapturing

    // ── Staged changes ───────────────────────────────────────────────────────
    // Read-only here. The draft is KeybindService's, so both settings surfaces
    // and every rebuilt window see the same one.
    readonly property var  _pending:   KeybindService.staged
    readonly property bool hasPending: KeybindService.hasStaged

    function _addPending(action, mods, key) { KeybindService.stage(action, mods, key) }
    function _clearPending(action)          { KeybindService.unstage(action) }

    // Apply, not Save. On this page persisting and taking effect are the same
    // write — the file IS what the compositor reads — so there is one act and
    // it takes the word that promises the change becomes real. The bar says it
    // also saved; see settings-semantics.js's APPLY_IS_ALSO_SAVE.
    function _applyPending() { KeybindService.applyStaged() }

    // ── Groups ────────────────────────────────────────────────────────────────
    readonly property var _groups: KeybindService.groupedActions

    // ── Keyboard (UI/UX roadmap v3 Phase 21) ─────────────────────────────────
    // The list template (src/popups/WifiTab.qml): the whole scroller is ONE
    // Tab stop. Up/Down move a highlight by the action's own key — never an
    // index, since _groups is rebuilt from an object and nothing promises a
    // stable order across it — and Return/Space opens capture on the
    // highlighted row (its pill's own action). A row's Clear/Reset/pill only
    // join the Tab order while their row is highlighted, so 70 keybinds is
    // not 70+ Tab stops.
    property string _curAction:   ""
    property bool   _listFocused: false

    readonly property var _allActions: {
        var out = []
        for (var i = 0; i < root._groups.length; i++)
            out = out.concat(root._groups[i].actions)
        return out
    }

    function _stepRow(d) {
        var list = root._allActions
        if (list.length === 0) return
        var i = list.indexOf(root._curAction)
        root._curAction = i < 0 ? list[d > 0 ? 0 : list.length - 1]
                                : list[Math.max(0, Math.min(list.length - 1, i + d))]
    }

    // Reaches into the two nested Repeaters (groups, then their rows) by the
    // stable action key. _groupsRepeater's delegate aliases its own row
    // Repeater as `actionsRepeater` for exactly this.
    function _rowFor(action) {
        for (var g = 0; g < _groupsRepeater.count; g++) {
            var grp = _groupsRepeater.itemAt(g)
            if (!grp) continue
            var rep = grp.actionsRepeater
            for (var i = 0; i < rep.count; i++) {
                var r = rep.itemAt(i)
                if (r && r.action === action) return r
            }
        }
        return null
    }

    // Keeps the highlighted row in the Flickable's viewport, and is also what
    // a completed row action (Clear, Reset, or capture finishing) calls after
    // handing focus back to the list.
    function _scrollToCurrent() {
        var r = root._rowFor(root._curAction)
        if (!r) return
        var top = r.mapToItem(_col, 0, 0).y
        // The bar covers the bottom of the list while it shows.
        var view = _list.height - root.bottomInset
        if (top < _list.contentY) _list.contentY = top
        else if (top + r.height > _list.contentY + view)
            _list.contentY = top + r.height - view
    }

    // A row's own button just acted and, for Clear/Reset, may have hidden
    // itself (the pill read "Unbound", or the value is now the default) —
    // there is nothing left under the keyboard's focus, so it goes back to
    // the list, on the row that was just touched.
    function _focusList() {
        _list.forceActiveFocus()
        root._scrollToCurrent()
    }

    // ── What this page does, and what it is holding ───────────────────────
    // Two lines, both shared with every other settings page: the lifecycle
    // statement, and the bar that appears only while there is a draft. Neither
    // is hand-drawn here any more — the old banner had its own geometry, its
    // own hardcoded colours and its own words ("Discard", "Save"), none of
    // which any other page used.
    // On CfgScroll's banner line (UI/UX Phase 17): 12 px in, like every other
    // page's lifecycle line and the list below it. At x: 0 it sat 12 px left of
    // the page's own content.
    CfgLifecycle {
        id: _lifecycle
        anchors.left: parent.left
        anchors.leftMargin: 12
        y: 8
        width: root.width - 16
        lifecycle: "staged"

        // One place at a time, the rule the Display page follows: while there
        // is a draft the failure belongs on the bar, beside the intent it did
        // not destroy. With no draft there is no bar — and the per-row ↺ and
        // Misc's "reset all shortcuts" both write without staging anything, so
        // without this a refused write from either was graded and then had
        // nowhere to appear.
        error: KeybindService.hasStaged || SettingsLook.on ? "" : KeybindService.lastError
    }

    // The draft's bar is the settings host's CfgApplyBar, floating over the
    // bottom of the page. It used to sit up here, above a seventy-row list
    // that scrolled away from it.
    readonly property CfgCommit commit: CfgCommit {
        count: Object.keys(root._pending).length
        noun:  "shortcut"

        // One act, one button. The write to keybinds.json is what makes the
        // shortcut work, so there is no honest Save that is not also an Apply.
        canApply: true
        canSave:  false
        busy:     KeybindService.applying
        error:    KeybindService.lastError
        note:     KeybindService.lastError === "" ? (SettingsLook.on ? "Apply also saves it." : Semantics.APPLY_IS_ALSO_SAVE) : ""

        // While a row is capturing, every key belongs to the capture: Ctrl+S
        // may be the very combination being bound.
        shortcutsEnabled: !root.anyCapturing

        onApplyRequested:  root._applyPending()
        onRevertRequested: KeybindService.revertStaged()
    }

    // Room under the last row for that bar, set by the host while it shows
    // (CfgScroll's property of the same name; this page has its own Flickable).
    property real bottomInset: 0

    // ── Scrollable list ───────────────────────────────────────────────────────
    // The new look's list. It is a page of its own kind (CfgScroll), so what
    // the window asks of a page is passed on to it.
    Loader {
        id: _look
        anchors.fill: parent
        active: SettingsLook.on
        source: active ? "pages/KeybindsLook.qml" : ""
        onLoaded: {
            item.page = root
            item.bottomInset = Qt.binding(() => root.bottomInset)
        }
    }
    function toTop()          { if (_look.item) _look.item.toTop() }
    function jumpTo(name)     { return _look.item ? _look.item.jumpTo(name) : false }
    function firstControl(it) { return _look.item ? _look.item.firstControl(it) : null }
    onVisibleChanged: if (!root.visible) root._capturing = ""

    Flickable {
        id: _list
        visible: !SettingsLook.on
        anchors {
            top:         _lifecycle.bottom
            left:        parent.left
            right:       parent.right
            bottom:      parent.bottom
            // CfgScroll's geometry (UI/UX Phase 17): the flick 4 in from the page,
            // so a row's surface reaches 8 past its text, which sits on the same
            // 12 px edge as the lifecycle line and every other page's rows.
            leftMargin:  4
            rightMargin: 4
            bottomMargin: 12
            topMargin:   6
        }
        contentWidth:   width
        contentHeight:  _col.implicitHeight + 16 + root.bottomInset
        clip:           true
        boundsBehavior: Flickable.StopAtBounds

        activeFocusOnTab: root._allActions.length > 0
        Accessible.role:  Accessible.List
        Accessible.name:  "Keyboard shortcuts"
        onActiveFocusChanged: {
            root._listFocused = activeFocus
            if (activeFocus && root._allActions.indexOf(root._curAction) < 0)
                root._stepRow(1)
        }
        Keys.onPressed: function (event) {
            if      (event.key === Qt.Key_Down) root._stepRow(1)
            else if (event.key === Qt.Key_Up)   root._stepRow(-1)
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter
                     || event.key === Qt.Key_Space) {
                var row = root._rowFor(root._curAction)
                if (row) row.primary()
            } else return
            event.accepted = true
            root._scrollToCurrent()
        }

        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
            contentItem: Rectangle {
                implicitWidth: 3; implicitHeight: 40; radius: 1.5
                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.22)
            }
            background: Item {}
        }

        Column {
            id: _col
            width:   parent.width - 8   // the scrollbar's lane
            spacing: 2

            Repeater {
                id: _groupsRepeater
                model: SettingsLook.on ? [] : root._groups
                delegate: Column {
                    id: _groupDelegate
                    required property var modelData
                    required property int index
                    // Exposed so root._rowFor() can reach into this group's
                    // own row Repeater from outside — two nested Repeaters,
                    // one lookup by the row's stable action key.
                    readonly property Repeater actionsRepeater: _rowsRepeater
                    width:   _col.width
                    spacing: 2

                    // The shared section label (UI/UX Phase 17) — this was the last
                    // copy of the old 9 px accent-at-.55 heading, 2.37:1 on the light
                    // sheet — in CfgSection's slot (18 first, 30 after), on the edge.
                    Item {
                        width:  parent.width
                        height: index > 0 ? 30 : 18
                        SectionLabel {
                            anchors.left:         parent.left
                            anchors.leftMargin:   8
                            anchors.bottom:       parent.bottom
                            anchors.bottomMargin: 6
                            text:                 modelData.name
                        }
                    }

                    Repeater {
                        id: _rowsRepeater
                        model: modelData.actions
                        delegate: BindRow {
                            id: _br
                            required property string modelData
                            width:        _col.width
                            action:       modelData
                            isCapturing:  root._capturing === modelData
                            pendingCombo: root._pending[modelData] || null
                            onRequestCapture: root._capturing = modelData
                            onReleaseCapture: root._capturing = ""
                            onCaptureAccepted: function(newMods, newKey) {
                                root._addPending(_br.action, newMods, newKey)
                            }
                        }
                    }
                }
            }
        }
    }
    function _isMod(k) {
        return k === Qt.Key_Shift    || k === Qt.Key_Control  ||
               k === Qt.Key_Meta     || k === Qt.Key_Alt      ||
               k === Qt.Key_Super_L  || k === Qt.Key_Super_R  ||
               k === Qt.Key_Hyper_L  || k === Qt.Key_Hyper_R  ||
               k === Qt.Key_AltGr    || k === Qt.Key_CapsLock ||
               k === Qt.Key_NumLock  || k === Qt.Key_ScrollLock
    }

    function _mods(flags) {
        var p = []
        if (flags & Qt.MetaModifier)    p.push("SUPER")
        if (flags & Qt.ShiftModifier)   p.push("SHIFT")
        if (flags & Qt.ControlModifier) p.push("CTRL")
        if (flags & Qt.AltModifier)     p.push("ALT")
        return p.join(" + ")
    }

    function _keyName(k) {
        if (root._isMod(k)) return ""
        if (k >= Qt.Key_A && k <= Qt.Key_Z)    return String.fromCharCode(k)
        if (k >= Qt.Key_0 && k <= Qt.Key_9)    return String.fromCharCode(k)
        if (k >= Qt.Key_F1 && k <= Qt.Key_F35) return "F" + (k - Qt.Key_F1 + 1)
        var m = {}
        m[Qt.Key_Escape]       = "Escape"
        m[Qt.Key_Return]       = "Return"
        m[Qt.Key_Enter]        = "KP_Enter"
        m[Qt.Key_Tab]          = "Tab"
        m[Qt.Key_Backspace]    = "BackSpace"
        m[Qt.Key_Delete]       = "Delete"
        m[Qt.Key_Insert]       = "Insert"
        m[Qt.Key_Home]         = "Home"
        m[Qt.Key_End]          = "End"
        m[Qt.Key_PageUp]       = "Prior"
        m[Qt.Key_PageDown]     = "Next"
        m[Qt.Key_Left]         = "Left"
        m[Qt.Key_Right]        = "Right"
        m[Qt.Key_Up]           = "Up"
        m[Qt.Key_Down]         = "Down"
        m[Qt.Key_Space]        = "Space"
        m[Qt.Key_Print]        = "Print"
        m[Qt.Key_Pause]        = "Pause"
        m[Qt.Key_Minus]        = "minus"
        m[Qt.Key_Equal]        = "equal"
        m[Qt.Key_BracketLeft]  = "bracketleft"
        m[Qt.Key_BracketRight] = "bracketright"
        m[Qt.Key_Backslash]    = "backslash"
        m[Qt.Key_Semicolon]    = "semicolon"
        m[Qt.Key_Apostrophe]   = "apostrophe"
        m[Qt.Key_Comma]        = "comma"
        m[Qt.Key_Period]       = "period"
        m[Qt.Key_Slash]        = "slash"
        m[Qt.Key_QuoteLeft]    = "grave"
        return m[k] || ""
    }

    // ── BindRow ───────────────────────────────────────────────────────────────
    component BindRow: Item {
        id: br

        property string action:      ""
        property bool   isCapturing: false
        property var    pendingCombo: null   // { mods, key } or null

        signal requestCapture()
        signal releaseCapture()
        signal captureAccepted(string newMods, string newKey)

        // Capture internals
        property int    _pressedMods: 0
        property string _liveMods:    ""
        property string capturedMods: ""
        property string capturedKey:  ""

        // Derived from service + pending
        readonly property var    _b:         KeybindService.keybinds[action]
        readonly property var    _def:       KeybindService._defaults[action]
        readonly property bool _isUnbound: br._pillText === "Unbound"
        readonly property bool   _isPending: br.pendingCombo !== null && br.pendingCombo !== undefined
        readonly property bool   _isDefault: {
            if (!br._def) return true
            var m = br._isPending ? br.pendingCombo.mods : (br._b ? br._b.mods : "")
            var k = br._isPending ? br.pendingCombo.key  : (br._b ? br._b.key  : "")
            return m === br._def.mods && k === br._def.key
        }
        readonly property string _bindText: {
            if (!br._b || br._b.key === "") return "Unbound"
            return br._b.mods ? br._b.mods + " + " + br._b.key : br._b.key
        }
        // Show pending value in the pill when set
        readonly property string _pillText: {
            if (br._isPending) {
                if (br.pendingCombo.key === "") return "Unbound"
                return br.pendingCombo.mods ? br.pendingCombo.mods + " + " + br.pendingCombo.key : br.pendingCombo.key
            }
            return br._bindText
		}
		readonly property bool   _savedDupe: KeybindService.isDuplicate(action)

        readonly property bool _interactive: root._capturing === "" || br.isCapturing

        // Live conflict: effective keybind map (saved + staged edits) → Hyprland binds
        readonly property string _conflictLabel: {
            if (!br.capturedKey) return ""
            var other = KeybindService.conflictingAction(br.action, br.capturedMods,
                                                         br.capturedKey, root._pending)
            if (other !== "") {
                var b    = KeybindService.keybinds[other]
                var name = b ? b.label : other
                // The service reports the action only; the suffix tells the user
                // the clash is with a staged edit they can still discard.
                return root._pending[other] !== undefined ? name + " (pending)" : name
            }
            return KeybindService.wouldConflictHypr(br.capturedMods, br.capturedKey, root._pending)
        }
        readonly property bool _hasConflict: _conflictLabel !== ""

        // Highlighted by the keyboard (root._curAction, a stable action key —
        // see root's Keyboard comment above _allActions): this row's own
        // Clear/Reset/pill join the Tab order only while it is true.
        readonly property bool keyed: root._curAction === br.action

        // The list's Return/Space (KeybindsPage's Flickable Keys.onPressed):
        // same act as clicking the pill.
        function primary() {
            if (!br._interactive) return
            if (!CompositorService.can.keyboardInterception) return
            br.requestCapture()
        }

        Accessible.role: Accessible.ListItem
        Accessible.name: (br._b ? br._b.label : br.action) + ", " + br._pillText

        height: isCapturing ? 58 : 36
        clip: true
        Behavior on height { MotionMove { role: "surfaceEnterSmall" } }

        onIsCapturingChanged: {
            if (isCapturing) {
                br._pressedMods = 0
                br._liveMods    = ""
                br.capturedMods = ""
                br.capturedKey  = ""
                _captureArea._keyDown = false
                KeybindService.loadHyprBinds()   // refresh for conflict detection
                Qt.callLater(function() { _captureArea.forceActiveFocus() })
            } else {
                // Capture just ended (Escape, or a clean auto-accept): the
                // invisible capture Item can no longer hold focus, so it goes
                // back to the list, on the row that was just captured.
                root._curAction = br.action
                root._focusList()
            }
        }

        // ── Background ────────────────────────────────────────────────────────
        Rectangle {
            anchors.fill: parent
            radius: 8
            color: br.isCapturing
                ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.07)
                : _rH.hovered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.04) : "transparent"
            border.color: br._savedDupe
                ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.35)
                : br.isCapturing
                    ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.20)
                    : "transparent"
            border.width: 1
            Behavior on color { MotionColor { role: "state" } }
        }

        // Keyboard highlight — visible only while the LIST has focus, so it
        // never lingers after a pointer click and never shows during capture
        // (the capture UI below is its own indication). No negative margin:
        // `br` clips (below, for the capture-height Behavior), and a
        // Rectangle's border draws INSIDE its bounds, so an outset ring here
        // would be entirely in the clipped region — invisible. Drawn flush
        // instead; it overdraws the background's own 1px border, on the
        // highlighted row only.
        Rectangle {
            anchors.fill: parent
            radius: 8
            color: "transparent"; border.width: 2; border.color: Theme.accentText
            visible: br.keyed && root._listFocused && !br.isCapturing
        }

        // ── Invisible focus target for key capture ────────────────────────────
        Item {
            id: _captureArea
            anchors.fill: parent
            focus:   br.isCapturing
            visible: br.isCapturing

            // Set on a real key press seen HERE, cleared once consumed. Guards
            // against the Return/Space that OPENED capture: RimePressable (the
            // pill) and the list's own Keys.onPressed fire on PRESS, and
            // forceActiveFocus() lands on this Item (via Qt.callLater) before
            // that same key comes back up — so its RELEASE arrives here with
            // no matching press, and without this guard every keyboard-opened
            // capture would bind itself to Return. A pointer-opened capture
            // never has a stray release, so this only ever gates that case.
            property bool _keyDown: false

            Keys.onPressed: function(event) {
                event.accepted = true
                if (root._isMod(event.key)) {
                    br._liveMods = root._mods(event.modifiers)
                    return
                }
                // A held Return/Space that OPENED capture auto-repeats a press
                // here once focus arrives — ignore the repeats, or a long-ish
                // hold captures itself the same way the bare release used to.
                if (event.isAutoRepeat) return
                br._pressedMods = event.modifiers
                br._liveMods    = root._mods(event.modifiers)
                _captureArea._keyDown = true
            }

            Keys.onReleased: function(event) {
                event.accepted = true
                if (root._isMod(event.key)) {
                    if (!br.capturedKey) br._liveMods = root._mods(event.modifiers)
                    return
                }
                if (!_captureArea._keyDown) return   // see _keyDown above
                _captureArea._keyDown = false
                // Bare Escape = cancel without saving. Escape WITH a modifier
                // (e.g. dashboard-stats' CTRL + SHIFT + ESCAPE) is still
                // capturable below — this is the only place that convention
                // is enforced, so a bare Escape can never be bound.
                if (event.key === Qt.Key_Escape && br._pressedMods === Qt.NoModifier) {
                    br.releaseCapture()
                    return
                }
                var k = root._keyName(event.key)
                if (k !== "") {
                    var m = root._mods(br._pressedMods)
                    br.capturedMods = m
                    br.capturedKey  = k
                    // Auto-accept when the effective map (saved overlaid with the
                    // staged edits) and Hyprland both leave the combo free
                    if (KeybindService.conflictingAction(br.action, m, k, root._pending) === ""
                        && KeybindService.wouldConflictHypr(m, k, root._pending) === "") {
                        br.captureAccepted(m, k)
                        br.releaseCapture()
                    }
                    // else: stay open, show conflict warning
                }
            }
        }

        // ── Normal display ────────────────────────────────────────────────────
        Item {
            anchors { top: parent.top; left: parent.left; right: parent.right
                      leftMargin: 8; rightMargin: 8 }
            height: 36
            visible: !br.isCapturing

            Text {
                anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                text:           br._b ? br._b.label : br.action
                font.pixelSize: theme.fs(12)
                color:          br._savedDupe ? Theme.danger : (br._isUnbound ? Theme.textTertiary : Theme.textSecondary)
                Behavior on color { MotionColor { role: "state" } }
            }

            Row {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: 6

                // Saved duplicate warning
                Text {
                    visible: br._savedDupe
                    anchors.verticalCenter: parent.verticalCenter
                    text:           "⚠ " + KeybindService.conflictsWith(br.action)
                    // A conflict is information, not decoration: the caption
                    // size in full danger (it was 9 px at .75).
                    font.pixelSize: theme.typeCaption
                    color:          Theme.danger
                }

				// Clear bind. activeFocusOnTab only while this row is
                // highlighted (root._curAction) — see root's Keyboard comment.
                RimePressable {
                    id: _clrBtn
                    visible: br._pillText !== "Unbound"
                    width: 22; height: 22; radius: 6
                    hitMargin: 5   // 32 px; 6 px from its neighbours, so a margin never reaches their glyphs
                    interactive: br._interactive
                    activeFocusOnTab: br.keyed
                    Accessible.name: "Clear shortcut for " + (br._b ? br._b.label : br.action)
                    onActivated: {
                        root._addPending(br.action, "", "")
                        root._curAction = br.action
                        root._focusList()
                    }
                    Rectangle {
                        anchors.fill: parent; radius: parent.radius
                        color: _clrBtn.hovered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.09) : "transparent"
                        Behavior on color { MotionColor {} }
                    }
                    Text { anchors.centerIn: parent; text: "󰩺"; font.pixelSize: theme.fs(11)
                        color: _clrBtn.hovered ? Theme.danger : Theme.textTertiary }
                    RimeFocusRing { target: _clrBtn }
                }

                // Reset to default
                RimePressable {
                    id: _rstBtn
                    visible: !br._isDefault
                    width: 22; height: 22; radius: 6
                    hitMargin: 5
                    interactive: br._interactive
                    activeFocusOnTab: br.keyed
                    Accessible.name: "Reset " + (br._b ? br._b.label : br.action) + " to default"
                    onActivated: {
                        if (br._isPending) {
                            // If the saved value is already default, just drop pending
                            var def = KeybindService._defaults[br.action]
                            if (br._b && br._b.mods === def.mods && br._b.key === def.key)
                                root._clearPending(br.action)
                            else
                                root._addPending(br.action, def.mods, def.key)
                        } else {
                            // No pending → immediate save (reset is always safe)
                            KeybindService.resetBinding(br.action)
                        }
                        root._curAction = br.action
                        root._focusList()
                    }
                    Rectangle {
                        anchors.fill: parent; radius: parent.radius
                        color: _rstBtn.hovered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.09) : "transparent"
                        Behavior on color { MotionColor {} }
                    }
                    Text { anchors.centerIn: parent; text: "↺"; font.pixelSize: theme.fs(11)
                        color: _rstBtn.hovered ? Theme.active : Theme.textTertiary }
                    RimeFocusRing { target: _rstBtn }
                }

                // Binding pill — amber tint when a pending change is staged.
                // This row's primary action: the list's Return/Space calls
                // br.primary(), which does the same thing as activating this.
                RimePressable {
                    id: _pillBtn
                    height: 24; radius: 6
                    width:  _pillT.implicitWidth + 18
                    hitMargin: 2
                    interactive: br._interactive
                    activeFocusOnTab: br.keyed

                    // Live key capture needs the compositor to route every key
                    // to the shell while recording — a Hyprland submap. The
                    // capability says who can; the guard used to say `isNiri`,
                    // which is the negative-name check §17 exists to remove and
                    // which was simply WRONG on labwc: false there, so the UI
                    // offered capture, ShellState asked for interception, the
                    // adapter refused it, and the keys were captured by the
                    // shell AND still fired labwc's own bindings.
                    //
                    // rime-os #25 made that worse, because labwc's bindings are
                    // now really generated and really fire.
                    readonly property bool _canCapture:
                        CompositorService.can.keyboardInterception

                    Accessible.name: (br._isUnbound ? "Set shortcut for " : "Change shortcut for ")
                                     + (br._b ? br._b.label : br.action) + ", currently " + br._pillText

                    // interactive stays tied to br._interactive, not
                    // _canCapture, so the control still looks and hovers the
                    // same as before on a compositor that can't intercept —
                    // only the click/activate is the no-op it always was.
                    // (One deliberate miss: RimePressable's hover cursor is
                    // always the pointing hand; the old code showed an arrow
                    // when !_canCapture. Everywhere else this control speaks
                    // for itself; here that's the one pointer-only nuance a
                    // shared primitive doesn't carry over.)
                    onActivated: if (_pillBtn._canCapture) br.requestCapture()

                    Rectangle {
                        anchors.fill: parent
                        radius: parent.radius

                        color: br._isUnbound
                            ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.04)
                            : (_pillBtn.hovered
                                ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.16)
                                : Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.08))

                        // The staged tint is Theme.warning, the same one CfgCommit
                        // paints its bar with, so the pill and the bar telling you
                        // about it are visibly the same fact. It used to be
                        // Qt.rgba(1.0, 0.74, 0.22) written out by hand — a colour
                        // check-color-tokens.sh does not bound, because it does not
                        // look at plain decimals, and so it drifted alone.
                        border.color: br._isUnbound
                            ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                            : (br._isPending
                                ? Qt.rgba(Theme.warning.r, Theme.warning.g, Theme.warning.b, 0.55)
                                : Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.24))

                        border.width: 1
                        opacity: br._isUnbound ? 0.7 : 1.0

                        Behavior on color        { MotionColor { role: "state" } }
                        Behavior on border.color { MotionColor { role: "state" } }
                        Behavior on opacity      { MotionFade {} }
                    }

                    Text {
                        id: _pillT
                        anchors.centerIn: parent
                        text:           br._pillText
                        font.pixelSize: theme.typeCaption; font.family: Theme.fontMono
                        font.italic:    br._isUnbound

                        color: br._isUnbound
                            ? Theme.textSecondary
                            : (br._isPending ? Theme.warning : Theme.active)

                        Behavior on color { MotionColor { role: "state" } }
                    }

                    ToolTip.visible: !_pillBtn._canCapture && _pillBtn.hovered
                    ToolTip.text:    "Live capture needs a compositor that can route every key to the shell.\nEdit keybinds.json, RimeShellKeybinds.kdl or rc.xml by hand here."

                    RimeFocusRing { target: _pillBtn }
                }
            }
        }

        // ── Capture display ───────────────────────────────────────────────────
        Column {
            anchors { top: parent.top; left: parent.left; right: parent.right
                      leftMargin: 8; rightMargin: 8 }
            spacing: 0
            visible: br.isCapturing

            // Row 1: label + live capture pill + cancel
            Item {
                width: parent.width; height: 36

                Text {
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                    text:           br._b ? br._b.label : br.action
                    font.pixelSize: theme.fs(12)
                    color:          Theme.textSecondary
                }

                Row {
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    spacing: 6

                    // Live capture pill
                    Rectangle {
                        height: 24; radius: 6
                        width:  Math.max(120, _capT.implicitWidth + 18)
                        color:  Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.08)
                        border.color: br._hasConflict
                            ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.55)
                            : Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b,
                                      br.capturedKey !== "" ? 0.40 : 0.18)
                        border.width: 1
                        Behavior on border.color { MotionColor { role: "state" } }

                        Text {
                            id: _capT
                            anchors.centerIn: parent
                            font.pixelSize: theme.typeCaption; font.family: Theme.fontMono
                            color: br._hasConflict
                                ? Theme.danger
                                : br.capturedKey !== ""
                                    ? Theme.active
                                    : Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.45)
                            text: {
                                if (br.capturedKey !== "")
                                    return (br.capturedMods ? br.capturedMods + " + " : "") + br.capturedKey
                                if (br._liveMods !== "")
                                    return br._liveMods + " + ?"
                                return "Press a key..."
                            }
                        }
                    }

                    // Cancel — Escape also cancels
                    Rectangle {
                        width: 28; height: 24; radius: 6
                        color: _cnH.hovered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.09) : "transparent"
                        Behavior on color { MotionColor {} }
                        Text { anchors.centerIn: parent; text: "✕"; font.pixelSize: theme.fs(10)
                            color: Theme.textSecondary }
                        HoverHandler { id: _cnH; cursorShape: Qt.PointingHandCursor }
                        MouseArea { anchors.fill: parent; onClicked: br.releaseCapture() }
                    }
                }
            }

            // Row 2: conflict warning (fades in when there's a conflict)
            Item {
                width: parent.width; height: 22
                opacity: (br.capturedKey !== "" && br._hasConflict) ? 1 : 0
                Behavior on opacity { MotionFade {} }

                Text {
                    anchors { left: parent.left; leftMargin: 2; verticalCenter: parent.verticalCenter }
                    text:           "⚠  Conflicts with: " + br._conflictLabel
                    font.pixelSize: theme.typeCaption
                    color:          Theme.danger
                }
            }
        }

        // ── Key helpers ───────────────────────────────────────────────────────
        HoverHandler { id: _rH; enabled: !br.isCapturing }
    }
}
