import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../"
import "../nexus"
import "../components"
import "../components/controls"

// ─────────────────────────────────────────────────────────────────────────────
// CheatSheet — every shell shortcut on one sheet, SUPER+/ (`cheatsheet-toggle`).
//
// Grouped as Settings → Keybinds groups them (KeybindService.groupedActions),
// with the combination each action has now: the user's binding once
// keybinds.json has loaded, the default before, and only where this session's
// compositor delivers that combination (`delivered`). The field at the top
// filters by name, key or group. Escape, from anywhere on the sheet, clears a
// filter, then closes; so does a click outside the sheet.
//
// It gets out of the way of what it lists. It closes when a shortcut it shows
// is used: a shell surface opening (they all call Popups.closeAll(), which
// closes this too, or set one of the flags watched below), a new window (a
// launched app), another window becoming the active one (a focus or
// workspace move), and the session locking, so it is not there again after
// the unlock.
//
// Built while open and destroyed on close (shell.qml's LazyLoader): nothing of
// it runs while it is not on screen.
// ─────────────────────────────────────────────────────────────────────────────
PanelWindow {
    id: root

    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForScreen(root.screen) }

    color: "transparent"
    anchors { top: true; left: true; right: true; bottom: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: life.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // In and out as the other modals are; the window outlives `open` by its
    // exit (Popups.cheatSheetMapped keeps shell.qml's loader on until then).
    DialogLifecycle { id: life; name: "cheatsheet"; open: Popups.cheatSheetOpen }
    visible: life.mapped
    Connections {
        target: life
        // Unmapped: let the lifecycle finish its own handlers (the pacing
        // log among them) before the loader destroys this window.
        function onMappedChanged() {
            if (life.mapped) Popups.cheatSheetMapped = true
            else Qt.callLater(() => { if (!Popups.cheatSheetOpen) Popups.cheatSheetMapped = false })
        }
    }
    // Built already open, so `mapped` starts true and never changes into it.
    Component.onCompleted: {
        Popups.cheatSheetMapped = life.mapped
        root._openedOver = ToplevelManager.activeToplevel
        root._windowsAtOpen = root._windows
    }
    Component.onDestruction: Popups.cheatSheetMapped = false

    property string query: ""
    function close() { Popups.cheatSheetOpen = false }
    function escapePressed() {
        if (root.query !== "") { root.query = ""; filter.text = "" }
        else root.close()
    }
    Shortcut { sequence: "Escape"; enabled: life.open; onActivated: root.escapePressed() }

    // Something else came up: a shell surface, Settings, the notepad, or the
    // lock. Already up when the sheet opened (Settings behind it) is no reason.
    readonly property bool _overtaken: Popups.anyOpen || NexusState.open || NotepadState.open || LockState.locked
    on_OvertakenChanged: if (root._overtaken) root.close()
    // The lock on its own as well: with Settings or the notepad already up,
    // _overtaken is already true and locking would not change it, so the
    // sheet would be there again after the unlock.
    Connections {
        target: LockState
        function onLockedChanged() { if (LockState.locked) root.close() }
    }
    // Another window: one more than there were (an app a listed shortcut
    // started; labwc does not activate it while the sheet has the keyboard,
    // measured), or another becoming the active one (a focus or workspace
    // move). The one active under the sheet when it opened does not count,
    // nor does none: a compositor may take the toplevel's activation away
    // while an exclusive layer has the keyboard.
    property var _openedOver: null
    property int _windowsAtOpen: 0
    readonly property int _windows: ToplevelManager.toplevels.values.length
    on_WindowsChanged: if (root._windows > root._windowsAtOpen) root.close()
    Connections {
        target: ToplevelManager
        function onActiveToplevelChanged() {
            const t = ToplevelManager.activeToplevel
            if (t && t !== root._openedOver) root.close()
        }
    }

    // ── What this session delivers ───────────────────────────────────────────
    // Where the shell writes the compositor's keybinds (Hyprland, niri), every
    // bound combination reaches the shell. On labwc rime-os writes them, into
    // rc.xml, from an allowlist of actions, so a combination is listed only
    // when rc.xml's generated region binds it. Read once, while the sheet is
    // up; anywhere else nothing is known to be delivered.
    readonly property bool _rcXmlSession: !CompositorService.can.shellKeybinds && Compositor.isLabwc
    FileView {
        id: rcXml
        path: root._rcXmlSession ? Quickshell.env("HOME") + "/.config/labwc/rc.xml" : ""
        printErrors: false
    }
    // Shell "SUPER + SHIFT + N" and labwc "W-S-n" both to "S W n" form.
    function _norm(mods, key) {
        return mods.slice().sort().join(" ") + " " + String(key).toLowerCase()
    }
    // combination -> the shell action its <keybind> runs: the action id
    // shell-ipc.sh is handed, or the target of `rime shell ipc`. "" when the
    // bind runs something else (an app, a window action, `rime shell lock`),
    // which the sheet takes as delivered without knowing whose it is.
    readonly property var _rcXmlCombos: {
        const out = {}
        if (!root._rcXmlSession) return out
        const text = rcXml.text() || ""
        let begin = text.indexOf("RIME-KEYBINDS-BEGIN")
        if (begin < 0) begin = text.indexOf("APEX-KEYBINDS-BEGIN")
        if (begin < 0) return out
        let end = text.indexOf("KEYBINDS-END", begin)
        if (end < 0) end = text.length
        const re = /<keybind\s+key="([^"]+)"\s*>([\s\S]*?)<\/keybind>/g
        const region = text.slice(begin, end)
        let m
        while ((m = re.exec(region)) !== null) {
            const parts = m[1].split("-")
            const run = /shell-ipc\.sh\s+\S+\s+([A-Za-z0-9_-]+)"/.exec(m[2])
                     || /rime shell ipc\s+([A-Za-z0-9_-]+)/.exec(m[2])
            out[root._norm(parts.slice(0, -1), parts[parts.length - 1])] = run ? run[1] : ""
        }
        return out
    }
    readonly property var _modLetter: ({ SUPER: "W", CTRL: "C", ALT: "A", SHIFT: "S" })
    // Delivered for `action`: rc.xml binds the combination, and when the bind
    // runs a shell action, it is this one (a stale rc.xml can have the key on
    // another action, and then the row would name the wrong thing).
    function delivered(combo, action) {
        if (CompositorService.can.shellKeybinds) return true
        if (!root._rcXmlSession) return false
        const parts = combo.split("+").map(p => p.trim()).filter(p => p !== "")
        const key = parts.pop()
        const runs = root._rcXmlCombos[root._norm(parts.map(p => root._modLetter[p.toUpperCase()] || p), key)]
        if (runs === undefined) return false
        return runs === "" || runs === action
    }

    // The rows: one per action with a combination, in its group.
    readonly property var sections: {
        const q = root.query.trim().toLowerCase()
        const out = []
        for (const g of KeybindService.groupedActions) {
            const rows = []
            for (const a of g.actions) {
                // A key kept by an agent shortcut does nothing while they are off.
                if (!SettingsService.agentsEnabled && KeybindService.agentActions.indexOf(a) >= 0) continue
                const def = KeybindService._defaults[a]
                const combo = KeybindService.shortcutText(a)
                if (combo === "" || !def || !root.delivered(combo, a)) continue
                const label = def.label || a
                if (q !== "" && label.toLowerCase().indexOf(q) < 0 && combo.toLowerCase().indexOf(q) < 0
                        && String(g.name).toLowerCase().indexOf(q) < 0)
                    continue
                rows.push({ label: label, combo: combo })
            }
            if (rows.length > 0) out.push({ name: g.name, rows: rows })
        }
        return out
    }

    Rectangle {
        anchors.fill: parent
        color: "black"
        opacity: 0.35 * life.scrimK()
        MouseArea { anchors.fill: parent; onClicked: root.close() }
    }

    Rectangle {
        id: card
        objectName: "cheatSheet"
        width: Math.min(root.width - root.theme.px(80), root.theme.px(860))
        height: Math.min(root.height - root.theme.px(80), root.theme.px(620))
        anchors.centerIn: parent
        opacity: life.content * life.alpha
        scale: life.cardScale()
        radius: root.theme.radiusXL
        color: Theme.background
        border.color: Theme.outlineSoft
        border.width: 1
        Accessible.role: Accessible.Dialog
        Accessible.name: "Keyboard shortcuts"

        Elevation { target: card; level: "modal" }
        MouseArea { anchors.fill: parent }   // a click on the sheet is not outside it

        Item {
            id: head
            anchors { left: parent.left; right: parent.right; top: parent.top
                      margins: root.theme.px(18) }
            height: root.theme.px(36)

            Text {
                id: title
                anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                text: "Keyboard shortcuts"
                color: Theme.textPrimary
                font.pixelSize: root.theme.typePageTitle
                font.weight: Font.DemiBold
            }

            Rectangle {
                anchors { left: title.right; leftMargin: root.theme.px(18); right: closeBtn.left
                          rightMargin: root.theme.px(12); verticalCenter: parent.verticalCenter }
                height: root.theme.px(32)
                radius: root.theme.radiusM
                color: Theme.surfaceHigh
                border.width: 1
                border.color: filter.activeFocus ? Theme.accentText : Theme.outlineSoft

                TextInput {
                    id: filter
                    objectName: "cheatSheetFilter"
                    anchors { fill: parent; leftMargin: root.theme.px(12); rightMargin: root.theme.px(12) }
                    verticalAlignment: TextInput.AlignVCenter
                    font.pixelSize: root.theme.typeBody
                    color: Theme.textPrimary
                    clip: true
                    focus: true
                    selectByMouse: true
                    Accessible.role: Accessible.EditableText
                    Accessible.name: "Filter shortcuts"
                    onTextEdited: { root.query = text; body.contentY = 0 }
                    Keys.onPressed: function (event) {
                        InputModality.key(event)
                        if (event.key === Qt.Key_Escape) {
                            root.escapePressed()
                        } else if (event.key === Qt.Key_Down) {
                            body.contentY = Math.min(Math.max(0, body.contentHeight - body.height), body.contentY + root.theme.px(60))
                        } else if (event.key === Qt.Key_Up) {
                            body.contentY = Math.max(0, body.contentY - root.theme.px(60))
                        } else return
                        event.accepted = true
                    }
                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        visible: filter.text === ""
                        text: "Filter by name or key"
                        font: filter.font
                        color: Theme.textTertiary
                    }
                }
            }

            RimeIconButton {
                id: closeBtn
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                glyph: "󰅖"
                label: "Close shortcuts"
                radius: height / 2
                onActivated: root.close()
            }
        }

        Flickable {
            id: body
            anchors { left: parent.left; right: parent.right; top: head.bottom; bottom: parent.bottom
                      leftMargin: root.theme.px(18); rightMargin: root.theme.px(18)
                      topMargin: root.theme.px(12); bottomMargin: root.theme.px(14) }
            clip: true
            contentWidth: width
            contentHeight: flow.height
            boundsBehavior: Flickable.StopAtBounds

            Flow {
                id: flow
                width: body.width
                spacing: root.theme.px(18)

                Repeater {
                    model: root.sections
                    delegate: Column {
                        required property var modelData
                        width: (flow.width - flow.spacing) / 2
                        spacing: root.theme.px(2)

                        SectionLabel { width: parent.width; text: modelData.name; bottomPadding: root.theme.px(4) }

                        Repeater {
                            model: modelData.rows
                            delegate: Item {
                                required property var modelData
                                width: parent.width
                                height: root.theme.px(26)
                                Accessible.role: Accessible.StaticText
                                Accessible.name: modelData.label + ", " + modelData.combo
                                Text {
                                    anchors { left: parent.left; right: keys.left; rightMargin: root.theme.px(10)
                                              verticalCenter: parent.verticalCenter }
                                    text: modelData.label
                                    color: Theme.textSecondary
                                    font.pixelSize: root.theme.typeBody
                                    elide: Text.ElideRight
                                }
                                Text {
                                    id: keys
                                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                    text: modelData.combo
                                    color: Theme.textPrimary
                                    font.pixelSize: root.theme.typeCaption
                                    font.family: Theme.fontMono
                                }
                            }
                        }
                    }
                }
            }
        }

        Text {
            anchors.centerIn: body
            visible: root.sections.length === 0
            text: root.query !== "" ? "No shortcut matches “" + root.query + "”"
                                    : "No shortcut is bound in this session"
            color: Theme.textTertiary
            font.pixelSize: root.theme.typeBody
        }
    }
}
