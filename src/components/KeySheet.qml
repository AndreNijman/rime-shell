import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../"
import "../nexus"

// What the keyboard shortcut sheet lists and when it gets out of the way, for
// the classic sheet (windows/CheatSheet.qml) and the new bar's card
// (bar/panels/ShortcutsPanel.qml). Draws nothing.
Scope {
    id: root
    property bool   open: false          // on screen: only then does it watch anything
    property string query: ""
    signal overtaken()                   // one of the listed shortcuts was used, or the session locked

    // Call when the sheet comes up.
    property bool _ready: false
    onOpenChanged: if (!root.open) { root._ready = false; settle.stop() }
    function begin() {
        root._takeStock()
        root._ready = true
        settle.restart()
        if (root._rcXmlSession) rcXml.reload()
    }

    // The first to ask for the windows is told of them one by one only after
    // this, as if they had just opened (on niri nothing else in the shell asks):
    // for a moment they count as having been there.
    Timer { id: settle; interval: 300; onTriggered: root._takeStock() }
    function _takeStock() {
        root._openedOver = ToplevelManager.activeToplevel
        root._windowsAtOpen = root._windows
    }

    // Something else came up: a shell surface, Settings, the notepad, or the
    // lock. Already up when the sheet opened (Settings behind it) is no reason.
    readonly property bool _covered: Popups.anyOpen || NexusState.open || NotepadState.open || LockState.locked
    on_CoveredChanged: if (root.open && root._covered) root.overtaken()
    // The lock on its own as well: with Settings or the notepad already up,
    // _covered is already true and locking would not change it, so the
    // sheet would be there again after the unlock.
    Connections {
        target: LockState
        enabled: root.open
        function onLockedChanged() { if (LockState.locked) root.overtaken() }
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
    on_WindowsChanged: if (root.open && root._ready && !settle.running && root._windows > root._windowsAtOpen) root.overtaken()
    Connections {
        target: ToplevelManager
        enabled: root.open
        function onActiveToplevelChanged() {
            const t = ToplevelManager.activeToplevel
            if (t && t !== root._openedOver && root._ready && !settle.running) root.overtaken()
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
}
