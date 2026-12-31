pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../"
import "../../"
import "keybindText.js" as KeybindText

QtObject {
    id: root

    readonly property string _shellDir: Quickshell.shellDir
    readonly property string _configDir: Quickshell.env("HOME") + "/.config/rime-shell"
    // The Hyprland artifact is a Lua module under the compositor's own config
    // directory, because that is the only place `require("rime.shell-keybinds")`
    // resolves: Hyprland prepends the config FILE's directory to package.path,
    // so a module anywhere else cannot be named. It used to be a hyprlang
    // fragment beside the niri one in ~/.config/rime-shell, sourced by an
    // absolute path (P0-025).
    readonly property string _hyprDir:  Quickshell.env("HOME") + "/.config/hypr"
    readonly property string _luaPath:  _hyprDir + "/rime/shell-keybinds.lua"
    readonly property string _kdlPath:  _configDir + "/RimeShellKeybinds.kdl"
    readonly property string _jsonPath: _configDir + "/src/user_data/keybinds.json"

    // How the generator recognises its own output, and the module the user's
    // own binds are moved to when it does not. Both are read by
    // src/scripts/rime-keybinds-rescue.sh, which runs before every write (and
    // also accepts the marker the shell wrote before the rename).
    //
    // The user module is named by its last part only: the generated file
    // requires it, and the Rime defaults, under the prefix it was itself
    // required by (see _genLua), so it works from ~/.config/hypr/rime and from
    // an ~/.config/hypr/apex the OS has not moved yet.
    readonly property string _luaMarker: "RIME-SHELL-GENERATED"
    readonly property string _legacyLuaMarker: "APEX-SHELL-GENERATED"   // rime-rename: keep (read by the APEX shell's rescue, see _genLua)
    readonly property string _userModule: "shell-keybinds-user"
    readonly property string _rescue: _shellDir + "/src/scripts/rime-keybinds-rescue.sh"

    // ── Capture gate ──────────────────────────────────────────────────────────
    // Set true by KeybindsPage while a combo is being recorded.
    // In your state handler (ShellState / Popups), observe this and dispatch:
    //   true  →  hyprctl dispatch submap, clean
    //   false →  hyprctl dispatch submap, reset
    property bool isCapturing: false

    // ── Defaults ──────────────────────────────────────────────────────────────
    readonly property var _defaults: ({
        "app-terminal":       { mods: "SUPER",         key: "T",      label: "Terminal",              group: "Applications", type: "exec",     command: "$terminal" },
        "window-close":       { mods: "SUPER",         key: "Q",      label: "Quit Window",           group: "Applications", type: "dispatch", dispatcher: "killactive", arg: "" },
        "app-browser":        { mods: "SUPER",         key: "W",      label: "Browser",               group: "Applications", type: "exec",     command: "$browser" },
        "app-files":          { mods: "SUPER",         key: "E",      label: "File Manager",          group: "Applications", type: "exec",     command: "$fileManager" },
        "session-lock":       { mods: "SUPER",         key: "L",      label: "Lock Screen",           group: "Applications", type: "exec",     command: "$qsIpc lockscreen lock" },
        "dashboard-home":     { mods: "SUPER",         key: "D",      label: "Dashboard: Home",       group: "Dashboard"      },
        "dashboard-stats":    { mods: "CTRL + SHIFT",  key: "ESCAPE", label: "Dashboard: System",     group: "Dashboard"      },
        "dashboard-kanban":   { mods: "SUPER",        key: "Z",      label: "Dashboard: Tasks",     group: "Dashboard"      },
        // Agents and Phone open from the Dashboard's More menu, and their IPC targets always existed; here they become
        // bindable. Unbound by default: no combination is left that is free
        // in this table, rime-os's Hyprland binds and niri's default config
        // and also says "agents" or "phone".
        "dashboard-agents":   { mods: "",             key: "",       label: "Dashboard: Agents",    group: "Dashboard"      },
        "dashboard-phone":    { mods: "",             key: "",       label: "Dashboard: Phone",     group: "Dashboard"      },
        "dashboard-launcher": { mods: "ALT",          key: "SPACE",  label: "Dashboard: Apps",      group: "Dashboard"      },
        "dashboard-config":   { mods: "SUPER",        key: "C",      label: "Settings",             group: "Popups"         },
        "PowerMenu-toggle":   { mods: "SUPER",        key: "ESCAPE", label: "Power Menu",           group: "Popups"         },
        "notification-toggle":{ mods: "SUPER",        key: "N",      label: "Notifications",        group: "Popups"         },
        "wallpaper-toggle":   { mods: "SUPER + SHIFT", key: "W",      label: "Wallpaper",            group: "Popups"         },
        "clipboard-toggle":   { mods: "SUPER",        key: "V",      label: "Clipboard",            group: "Popups"         },
        "context-menu":       { mods: "SUPER + SHIFT", key: "M",      label: "Desktop Menu",         group: "Popups"         },
        // The notepad (windows/Notepad.qml). N for note, beside SUPER+N's
        // notifications. Untyped, so it is the shell's own IPC on all three
        // sessions like the entries around it; free in the shell's table, in
        // rime-os's own Hyprland binds and in niri's default config.
        "notepad-toggle":     { mods: "SUPER + SHIFT", key: "N",      label: "Notepad",              group: "Popups"         },
        // The keyboard shortcut sheet (windows/CheatSheet.qml), in both
        // modes. SUPER+/ is free in this table, in rime-os's Hyprland binds
        // and in niri's default config (whose hotkey overlay is SUPER+SHIFT+/).
        "cheatsheet-toggle":  { mods: "SUPER",        key: "SLASH",  label: "Keyboard Shortcuts",   group: "Popups"         },
        "wifi-toggle":        { mods: "SUPER + ALT",   key: "W",      label: "Network: Wi-Fi",       group: "Network Tabs"   },
        "bluetooth-toggle":   { mods: "SUPER + ALT",   key: "B",      label: "Network: Bluetooth",   group: "Network Tabs"   },
        "vpn-toggle":         { mods: "SUPER + ALT",   key: "G",      label: "Network: VPN",         group: "Network Tabs"   },
        "hotspot-toggle":     { mods: "SUPER + ALT",   key: "H",      label: "Network: Hotspot",     group: "Network Tabs"   },
        "audioOut-toggle":    { mods: "SUPER",        key: "A",      label: "Audio: Output",        group: "Audio Tabs"     },
        "audioIn-toggle":     { mods: "SUPER + ALT",   key: "I",      label: "Audio: Input",         group: "Audio Tabs"     },
        "audioMix-toggle":    { mods: "SUPER",        key: "M",      label: "Audio: Devices",       group: "Audio Tabs"     },
        // Media keys on CTRL+SUPER, which nothing else in either session uses.
        // These duplicate the XF86 hardware keys deliberately: laptops without
        // dedicated media keys, and external keyboards that do not emit them,
        // otherwise have no way to drive playback.
        //
        // `repeat` emits Hyprland's `bindel` instead of `bind`, so holding a
        // volume or brightness key keeps stepping. Transport keys are one-shot.
        // Volume goes through wpctl and brightness through brightnessctl, the
        // same commands the XF86 keys use, so the shell's OSD reacts to both
        // without either compositor telling it anything.
        "media-play-pause":   { mods: "CTRL + SUPER", key: "SPACE",  label: "Play / Pause",         group: "Media", type: "exec", command: "bash " + root._shellDir + "/src/scripts/media-key.sh play-pause" },
        "media-next":         { mods: "CTRL + SUPER", key: "RIGHT",  label: "Next Track",           group: "Media", type: "exec", command: "bash " + root._shellDir + "/src/scripts/media-key.sh next" },
        "media-previous":     { mods: "CTRL + SUPER", key: "LEFT",   label: "Previous Track",       group: "Media", type: "exec", command: "bash " + root._shellDir + "/src/scripts/media-key.sh previous" },
        "volume-up":          { mods: "CTRL + SUPER", key: "EQUAL",  label: "Volume Up",            group: "Media", type: "exec", repeat: true, command: "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+" },
        "volume-down":        { mods: "CTRL + SUPER", key: "MINUS",  label: "Volume Down",          group: "Media", type: "exec", repeat: true, command: "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-" },
        "volume-mute":        { mods: "CTRL + SUPER", key: "0",      label: "Mute",                 group: "Media", type: "exec", command: "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle" },
        "brightness-up":      { mods: "CTRL + SUPER", key: "UP",     label: "Brightness Up",        group: "Media", type: "exec", repeat: true, command: "brightnessctl set 5%+" },
        "brightness-down":    { mods: "CTRL + SUPER", key: "DOWN",   label: "Brightness Down",      group: "Media", type: "exec", repeat: true, command: "brightnessctl set 5%-" },
        // The volume and brightness panel (popups/QuickControl.qml,
        // `quick-toggle`). This and the Dashboard's More menu are its ways in. SUPER+ALT+A, A for audio beside SUPER+A's output pane:
        // free in this table, in rime-os's Hyprland binds and labwc rc.xml,
        // and in niri's default config (whose only Mod+Alt binds are L and S).
        "quick-toggle":       { mods: "SUPER + ALT",  key: "A",      label: "Volume & Brightness",  group: "Quick Settings" },
        "focus-toggle":       { mods: "SUPER",        key: "B",      label: "Focus Mode",           group: "Quick Settings" },
        "screenrec-on":       { mods: "ALT",          key: "F9",     label: "Screen Recording",     group: "Quick Settings" },
        // Roadmap P1-023, ROADMAP.md §8.2. Deliberately NO `type` field, and
        // that is not a style choice — it is the only form that reaches all
        // three compositors. An untyped entry becomes
        // `qs -p <shell> ipc call voice-ptt toggle` in _genLua and _genKdl
        // automatically, and rime-os's /usr/libexec/rime-labwc-keybinds
        // translates the ACTION ID through its VERBS allowlist
        // (`"voice-ptt": "voice"` -> `rime shell voice`). Written the obvious
        // way instead — `type: "exec", command: "$qsIpc voice-ptt toggle"` —
        // it would work on Hyprland and niri and be silently skipped on
        // labwc, because that generator's exec arm substitutes only
        // $terminal/$browser/$fileManager and drops any command still
        // starting with `$`. Two compositors out of the three the acceptance
        // criterion names, reading like three. tests/check-push-to-talk.sh
        // asserts the absence of the field for that reason.
        //
        // SUPER+ALT+V because SUPER+V is the clipboard. Checked as data rather
        // than by eye: the suite evaluates the whole _defaults table and fails
        // on any two entries sharing a combo.
        "voice-ptt":          { mods: "SUPER + ALT",  key: "V",      label: "Push to Talk",         group: "Quick Settings" },
        // Roadmap P2-003, "screen reader … validated". The image has shipped
        // orca since round 18b and deliberately autostarts nothing — a reader
        // that starts unbidden talks over a sighted user's first boot — which
        // left the feature with no way in at all. The only route to a reader
        // was to open a terminal and type `orca`, and opening a terminal is
        // exactly what somebody who cannot see the screen cannot do first.
        //
        // SUPER+ALT+S is GNOME's combination for the same action, so the one
        // shortcut a screen-reader user is most likely to already know carries
        // over. SUPER+S is the scratchpad and SUPER+SHIFT+S moves to it; the
        // whole table is compared combo against combo by
        // tests/check-push-to-talk.sh, so this is checked as data rather than
        // by eye.
        //
        // `type: "exec"` with an ABSOLUTE command, deliberately, and it is the
        // opposite choice to voice-ptt's above for a reason worth stating.
        // An untyped entry becomes `qs ipc call screenreader-toggle …`, which
        // routes the reader's on-switch through the shell's own IPC — so a
        // shell that has crashed, or has not started, takes the switch down
        // with it, and a user with no reader and no visible desktop has nothing
        // left to press. rime-os's labwc generator drops a command only when it
        // still begins with `$` after variable substitution, so an absolute
        // path reaches all three sessions: _genLua (Hyprland), _genKdl (niri)
        // and /usr/libexec/rime-labwc-keybinds (labwc).
        "screenreader-toggle":{ mods: "SUPER + ALT",  key: "S",      label: "Screen Reader",        group: "Quick Settings", type: "exec", command: "/usr/libexec/rime-screen-reader toggle" },
        "screenshot-area":    { mods: "",             key: "PRINT",  label: "Screenshot Area",      group: "Window Management", type: "exec", command: "bash " + root._shellDir + "/src/scripts/screenshot.sh area" },
        "screenshot-screen":  { mods: "SUPER",        key: "PRINT",  label: "Screenshot Screen",    group: "Window Management", type: "exec", command: "bash " + root._shellDir + "/src/scripts/screenshot.sh screen" },
        "window-fullscreen":  { mods: "SUPER",        key: "F",      label: "Toggle Fullscreen",    group: "Window Management", type: "dispatch", dispatcher: "fullscreen", arg: "0" },
        "window-floating":    { mods: "SUPER + SHIFT", key: "SPACE",  label: "Toggle Floating",      group: "Window Management", type: "dispatch", dispatcher: "togglefloating", arg: "" },
        "window-pseudo":      { mods: "SUPER",        key: "P",      label: "Toggle Pseudotile",    group: "Window Management", type: "dispatch", dispatcher: "pseudo", arg: "" },
        "window-split":       { mods: "SUPER",        key: "J",      label: "Toggle Split",         group: "Window Management", type: "dispatch", dispatcher: "layoutmsg", arg: "togglesplit" },
        "focus-left":         { mods: "SUPER",        key: "LEFT",   label: "Focus Left",           group: "Window Management", type: "dispatch", dispatcher: "movefocus", arg: "l" },
        "focus-right":        { mods: "SUPER",        key: "RIGHT",  label: "Focus Right",          group: "Window Management", type: "dispatch", dispatcher: "movefocus", arg: "r" },
        "focus-up":           { mods: "SUPER",        key: "UP",     label: "Focus Up",             group: "Window Management", type: "dispatch", dispatcher: "movefocus", arg: "u" },
        "focus-down":         { mods: "SUPER",        key: "DOWN",   label: "Focus Down",           group: "Window Management", type: "dispatch", dispatcher: "movefocus", arg: "d" },
        "move-left":          { mods: "SUPER + SHIFT", key: "LEFT",   label: "Move Window Left",     group: "Window Management", type: "dispatch", dispatcher: "movewindow", arg: "l" },
        "move-right":         { mods: "SUPER + SHIFT", key: "RIGHT",  label: "Move Window Right",    group: "Window Management", type: "dispatch", dispatcher: "movewindow", arg: "r" },
        "move-up":            { mods: "SUPER + SHIFT", key: "UP",     label: "Move Window Up",       group: "Window Management", type: "dispatch", dispatcher: "movewindow", arg: "u" },
        "move-down":          { mods: "SUPER + SHIFT", key: "DOWN",   label: "Move Window Down",     group: "Window Management", type: "dispatch", dispatcher: "movewindow", arg: "d" },
        "workspace-1":        { mods: "SUPER",         key: "1",      label: "Workspace 1",          group: "Workspaces", type: "dispatch", dispatcher: "workspace", arg: "1" },
        "workspace-2":        { mods: "SUPER",         key: "2",      label: "Workspace 2",          group: "Workspaces", type: "dispatch", dispatcher: "workspace", arg: "2" },
        "workspace-3":        { mods: "SUPER",         key: "3",      label: "Workspace 3",          group: "Workspaces", type: "dispatch", dispatcher: "workspace", arg: "3" },
        "workspace-4":        { mods: "SUPER",         key: "4",      label: "Workspace 4",          group: "Workspaces", type: "dispatch", dispatcher: "workspace", arg: "4" },
        "workspace-5":        { mods: "SUPER",         key: "5",      label: "Workspace 5",          group: "Workspaces", type: "dispatch", dispatcher: "workspace", arg: "5" },
        "workspace-6":        { mods: "SUPER",         key: "6",      label: "Workspace 6",          group: "Workspaces", type: "dispatch", dispatcher: "workspace", arg: "6" },
        "workspace-7":        { mods: "SUPER",         key: "7",      label: "Workspace 7",          group: "Workspaces", type: "dispatch", dispatcher: "workspace", arg: "7" },
        "workspace-8":        { mods: "SUPER",         key: "8",      label: "Workspace 8",          group: "Workspaces", type: "dispatch", dispatcher: "workspace", arg: "8" },
        "workspace-9":        { mods: "SUPER",         key: "9",      label: "Workspace 9",          group: "Workspaces", type: "dispatch", dispatcher: "workspace", arg: "9" },
        "workspace-10":       { mods: "SUPER",         key: "0",      label: "Workspace 10",         group: "Workspaces", type: "dispatch", dispatcher: "workspace", arg: "10" },
        "move-workspace-1":   { mods: "SUPER + SHIFT", key: "1",      label: "Move to Workspace 1",  group: "Workspaces", type: "dispatch", dispatcher: "movetoworkspace", arg: "1" },
        "move-workspace-2":   { mods: "SUPER + SHIFT", key: "2",      label: "Move to Workspace 2",  group: "Workspaces", type: "dispatch", dispatcher: "movetoworkspace", arg: "2" },
        "move-workspace-3":   { mods: "SUPER + SHIFT", key: "3",      label: "Move to Workspace 3",  group: "Workspaces", type: "dispatch", dispatcher: "movetoworkspace", arg: "3" },
        "move-workspace-4":   { mods: "SUPER + SHIFT", key: "4",      label: "Move to Workspace 4",  group: "Workspaces", type: "dispatch", dispatcher: "movetoworkspace", arg: "4" },
        "move-workspace-5":   { mods: "SUPER + SHIFT", key: "5",      label: "Move to Workspace 5",  group: "Workspaces", type: "dispatch", dispatcher: "movetoworkspace", arg: "5" },
        "move-workspace-6":   { mods: "SUPER + SHIFT", key: "6",      label: "Move to Workspace 6",  group: "Workspaces", type: "dispatch", dispatcher: "movetoworkspace", arg: "6" },
        "move-workspace-7":   { mods: "SUPER + SHIFT", key: "7",      label: "Move to Workspace 7",  group: "Workspaces", type: "dispatch", dispatcher: "movetoworkspace", arg: "7" },
        "move-workspace-8":   { mods: "SUPER + SHIFT", key: "8",      label: "Move to Workspace 8",  group: "Workspaces", type: "dispatch", dispatcher: "movetoworkspace", arg: "8" },
        "move-workspace-9":   { mods: "SUPER + SHIFT", key: "9",      label: "Move to Workspace 9",  group: "Workspaces", type: "dispatch", dispatcher: "movetoworkspace", arg: "9" },
        "move-workspace-10":  { mods: "SUPER + SHIFT", key: "0",      label: "Move to Workspace 10", group: "Workspaces", type: "dispatch", dispatcher: "movetoworkspace", arg: "10" },
        "scratchpad-toggle":  { mods: "SUPER",         key: "S",      label: "Toggle Scratchpad",    group: "Workspaces", type: "dispatch", dispatcher: "togglespecialworkspace", arg: "magic" },
        "scratchpad-move":    { mods: "SUPER + SHIFT", key: "S",      label: "Move to Scratchpad",   group: "Workspaces", type: "dispatch", dispatcher: "movetoworkspace", arg: "special:magic" },
        // The workspace overview (IpcManager `overview-toggle`). Untyped, so it
        // is `qs -p <shell> ipc call overview-toggle toggle` on Hyprland and niri
        // (where the handler asks niri for its own overview).
        "overview-toggle":    { mods: "SUPER",         key: "TAB",    label: "Workspace Overview",   group: "Workspaces" },
        // The window switcher. `type: "switcher"` is not one bind but the set
        // _switcherBinds() derives from this combo: next, previous, cancel,
        // commit, and the RELEASE of the held modifier, which is what commits.
        // The release follows the modifier, which is why the model could not
        // offer this before.
        "window-switcher":    { mods: "ALT",           key: "TAB",    label: "Window Switcher",      group: "Window Management", type: "switcher" },
    })

    property var keybinds: ({})
    // Set at load. _explicit: the actions keybinds.json sets (a binding or an
    // unbind), the user's own choices. _yielded: action -> the action whose
    // saved combination took its default. A default the user never set gives
    // way when they have put something else on its combination, so a default
    // added in a later version can never land on a key the user already uses
    // (two actions on one chord: niri refuses the whole config, Hyprland fires
    // both). Unbound while it is taken, it is not saved as an unbind, and it
    // gets its default back once the combination is free.
    property var _explicit: ({})
    property var _yielded: ({})

    // ── Staged edits (roadmap P0-023, criterion 3) ────────────────────────────
    //
    // These used to live on KeybindsPage, as a `_pending` object on the page's
    // root Item. That was wrong in a way nothing on the page could show: the
    // settings pages were presented in TWO hosts — the dashboard's Config tab
    // and the Nexus window (one since UI/UX Phase 19) — and each host's
    // Repeater built its own instance
    // from PageRegistry. Two instances, two `_pending` maps. A user who staged
    // four rebinds in the dashboard and pressed "Open in window" arrived at an
    // empty Keybinds page and was told nothing.
    //
    // Worse, both hosts are rebuilt per entry in Quickshell.screens, so an
    // output arriving or leaving destroys and reconstructs every settings page
    // on the machine. Applying a display change is exactly that. The draft was
    // being thrown away by a different settings page.
    //
    // A singleton outlives all of it: one draft per session, seen by every
    // surface, surviving anything short of a shell restart.
    //
    // NOTHING HERE TOUCHES DISK. Staged means staged.
    property var staged: ({})
    readonly property bool hasStaged: Object.keys(root.staged).length > 0

    // Non-empty when the last write was refused. The page shows it and KEEPS
    // the staged edits, so the user's intent is still where they left it
    // (criterion 4).
    property string lastError: ""

    // True from the moment an apply starts until its write has been graded.
    property bool applying: false

    // The map to put back if the write is refused, and whether the write was
    // started by an apply. Both are read once, in _saveProc's onExited.
    property var  _rollback: null
    property bool _writeIsApply: false

    function stage(action, mods, key) {
        if (!root._defaults[action]) return
        if (root._defaults[action].type === "switcher" && String(key || "") !== "") {
            var why = root._switcherProblem(mods, key)
            if (why !== "") { root.lastError = why; return }
            root.lastError = ""
        }
        var copy = Object.assign({}, root.staged)
        copy[action] = { mods: mods, key: key }
        root.staged = copy
    }

    function unstage(action) {
        if (root.staged[action] === undefined) return
        var copy = Object.assign({}, root.staged)
        delete copy[action]
        root.staged = copy
    }

    // Revert: put back what was there before. The saved map is untouched, so
    // this is a drop rather than a write.
    function revertStaged() {
        root.staged = ({})
        root.lastError = ""
    }

    function applyStaged() {
        if (root.applying || !root.hasStaged) return
        root.applyEdits(root.staged)
    }

    // ── Hyprland binds cache ──────────────────────────────────────────────────
    // Refreshed each time a BindRow enters capture mode.
    property var _hyprBinds: []

    property var _hyprBindsProc: Process {
        command: ["hyprctl", "binds", "-j"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                try   { root._hyprBinds = JSON.parse(text.trim()) }
                catch (e) { root._hyprBinds = [] }
            }
        }
    }

    function loadHyprBinds() {
        if (!Compositor.isHyprland) return   // `hyprctl binds` is Hyprland-only
        _hyprBindsProc.running = false
        _hyprBindsProc.running = true
    }

    // Converts "SUPER + SHIFT" → Hyprland modmask integer
    function _modsToMask(modsStr) {
        var mask = 0
        var parts = modsStr.toUpperCase().split("+")
        for (var i = 0; i < parts.length; i++) {
            var p = parts[i].trim()
            if      (p === "SUPER") mask |= 64
            else if (p === "SHIFT") mask |= 1
            else if (p === "CTRL")  mask |= 4
            else if (p === "ALT")   mask |= 8
        }
        return mask
    }

    // Combos (modmask + lowercased key) that Rime Shell itself claims: every
    // bound action of the saved map, plus the caller's staged edits.
    // `hyprctl binds -j` reports the shell's own generated binds back to us, and
    // both sides are needed to recognise them: the saved map is what was last
    // written to the generated files (so it matches what hyprctl currently
    // holds), the staged edits are what the next write will claim.
    function _ownedCombos(overlay) {
        var owned = {}
        var ov    = overlay || {}
        var ks    = Object.keys(root.keybinds)
        for (var i = 0; i < ks.length; i++) {
            var b = root.keybinds[ks[i]]
            if (b && b.key) owned[_modsToMask(b.mods) + "+" + b.key.toLowerCase()] = true
            var p = ov[ks[i]]
            if (p && p.key) owned[_modsToMask(p.mods) + "+" + p.key.toLowerCase()] = true
            // The switcher is a set of binds (cancel, commit, the releases),
            // and hyprctl reports every one of them back.
            if (root._defaults[ks[i]] && root._defaults[ks[i]].type === "switcher") {
                var cands = [b, p, root._defaults[ks[i]]]
                for (var ci = 0; ci < cands.length; ci++) {
                    if (!cands[ci] || !cands[ci].key) continue
                    var sbs = root._switcherBinds(cands[ci].mods, cands[ci].key)
                    for (var si = 0; si < sbs.length; si++)
                        owned[_modsToMask(sbs[si].mods) + "+" + sbs[si].key.toLowerCase()] = true
                }
            }
        }
        return owned
    }

    // Returns a short description of a conflicting Hyprland bind that Rime Shell
    // does not own, or "".
    // Matching on `ipc call` used to be the "own binds" filter, which only
    // covered IPC actions: every dispatch/exec default (scratchpad move,
    // screenshots, workspace switches, app launches) is reported back by
    // hyprctl too and so conflicted with itself. Ownership is decided by combo
    // instead. Limitation: hyprctl carries no provenance, so an external bind
    // sharing a combo Rime Shell already owns is not reported.
    function wouldConflictHypr(mods, key, overlay) {
        var mask  = _modsToMask(mods)
        var k     = key.toLowerCase()
        var owned = _ownedCombos(overlay)
        for (var i = 0; i < root._hyprBinds.length; i++) {
            var b  = root._hyprBinds[i]
            var bk = (b.key || "").toLowerCase()
            if (b.submap !== "")                  continue  // ignore submaps
            if (b.mouse)                          continue  // ignore mouse binds
            if (owned[b.modmask + "+" + bk])      continue  // our own shell binds
            if (b.modmask === mask && bk === k) {
                var desc = b.dispatcher || ""
                if (b.arg) desc += ": " + b.arg.substring(0, 36)
                return desc || "Hyprland bind"
            }
        }
        return ""
    }

    // The actions by group, in the order the groups first appear in
    // _defaults: the Keybinds page's sections and the shortcut sheet's.
    // While agent features are off, their shortcuts are left out unless they
    // hold a key: that row stays, so the key can be seen and freed. A string,
    // so the rows are rebuilt only when this changes, not on every edit.
    readonly property var agentActions: ["dashboard-agents", "voice-ptt"]
    readonly property string _hiddenActions: SettingsService.agentsEnabled ? ""
        : root.agentActions.filter(a => root.shortcutText(a) === "").join(" ")
    readonly property var groupedActions: {
        var hidden = root._hiddenActions.split(" ")
        var groups = {}; var order = []
        var ks = Object.keys(root._defaults)
        for (var i = 0; i < ks.length; i++) {
            if (hidden.indexOf(ks[i]) >= 0) continue
            var g = root._defaults[ks[i]].group
            if (!groups[g]) { groups[g] = []; order.push(g) }
            groups[g].push(ks[i])
        }
        return order.map(function (g) { return { name: g, actions: groups[g] } })
    }

    // ── Internal duplicate detection ──────────────────────────────────────────
    // Comparison key for two bindings. Values are uppercased on write, but a
    // staged edit still carries the raw captured casing ("Escape") and a
    // hand-edited keybinds.json can carry any casing or spacing ("super+shift"),
    // so both sides are folded — the same way _modsToMask() already ignores both.
    // The combination an action is bound to, written the way the Keybinds
    // page writes it ("SUPER + N"), or "" when it has none. The user's binding
    // once the file has loaded, the default before that. For the bar's
    // tooltips and the shortcut sheet.
    function shortcutText(action) {
        const b = root.keybinds[action] ?? root._defaults[action]
        if (!b || !b.key) return ""
        return b.mods ? b.mods + " + " + b.key : b.key
    }
    // A bar tooltip: the control's name and, when it has one, its shortcut.
    function hint(name, action) {
        const s = action ? root.shortcutText(action) : ""
        return s !== "" ? name + "  ·  " + s : name
    }

    // Modifier order and spelling do not make a different combination:
    // "ALT + SUPER" and "super+alt" are SUPER + ALT, and CONTROL is CTRL.
    function _combo(mods, key) {
        const ms = String(mods || "").toUpperCase().split("+")
            .map(m => m.trim()).filter(m => m !== "")
            .map(m => m === "CONTROL" ? "CTRL" : m)
        const uniq = ms.filter((m, i) => ms.indexOf(m) === i).sort()
        return uniq.join("+") + "+" + String(key || "").toUpperCase().trim()
    }

    // combo → list of actions claiming it, for any keybind map.
    function _comboMapOf(map) {
        var m  = {}
        var ks = Object.keys(map)
        for (var i = 0; i < ks.length; i++) {
            var b = map[ks[i]]
            if (!b || !b.key) continue
            var combo = _combo(b.mods, b.key)
            if (!m[combo]) m[combo] = [ks[i]]
            else           m[combo] = m[combo].concat([ks[i]])
        }
        return m
    }

    readonly property var _comboMap: root._comboMapOf(root.keybinds)

    function isDuplicate(action) {
        var b = root.keybinds[action]
        if (!b || !b.key) return false
        var combo = _combo(b.mods, b.key)
        return !!(root._comboMap[combo] && root._comboMap[combo].length > 1)
    }

    function conflictsWith(action) {
        var b = root.keybinds[action]
        if (!b || !b.key) return ""
        var list = root._comboMap[_combo(b.mods, b.key)]
        if (!list || list.length < 2) return ""
        for (var i = 0; i < list.length; i++) {
            if (list[i] !== action) {
                var o = root.keybinds[list[i]]
                return o ? o.label : list[i]
            }
        }
        return ""
    }

    // Returns the action whose EFFECTIVE binding already claims mods+key, or "".
    // `overlay` is the Keybinds page's pending map ({ action: { mods, key } }):
    // a candidate resolves to its staged edit when it has one and to its saved
    // binding otherwise, so a combo freed by a staged clear counts as free and a
    // combo taken by a staged edit counts as taken. Only the action id is
    // returned — overlay entries carry no label, so naming is the caller's job.
    function conflictingAction(action, mods, key, overlay) {
        var combo = _combo(mods, key)
        var ov    = overlay || {}
        var ks    = Object.keys(root.keybinds)
        for (var i = 0; i < ks.length; i++) {
            if (ks[i] === action) continue
            var e = ov[ks[i]] !== undefined ? ov[ks[i]] : root.keybinds[ks[i]]
            if (!e || !e.key) continue   // an unbound action claims no combo
            if (_combo(e.mods, e.key) === combo) return ks[i]
        }
        return ""
    }

    // ── Load ──────────────────────────────────────────────────────────────────
    property var _loadProc: Process {
        command: ["bash", "-c",
            "[ -f '" + root._jsonPath + "' ] && cat '" + root._jsonPath + "' || echo '{}'"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                var merged = {}
                var explicit = {}
                var defs   = root._defaults
                var dkeys  = Object.keys(defs)
                for (var i = 0; i < dkeys.length; i++) {
                    var dk = dkeys[i]
                    merged[dk] = Object.assign({}, defs[dk])
                }
                try {
                    var saved = JSON.parse(text.trim())
                    var sk = Object.keys(saved)
                    for (var j = 0; j < sk.length; j++) {
                        var s = sk[j]
                        if (!merged[s] || !saved[s]) continue
                        var sm = saved[s].mods !== undefined ? saved[s].mods : merged[s].mods
                        var sk2 = saved[s].key !== undefined ? saved[s].key : merged[s].key
                        // A combo that is not a combo keeps the default: it is
                        // written into Lua and KDL (keybindText.js says why).
                        if (!KeybindText.comboOk(sm, sk2)) {
                            console.warn("KeybindService: ignoring the saved combo for " + s
                                         + ": not a key name")
                            continue
                        }
                        merged[s].mods = sm
                        merged[s].key  = sk2
                        explicit[s] = true
                    }
                } catch(e) {}
                const yielded = root._yieldDefaults(merged, explicit)
                root._explicit = explicit
                root._yielded  = yielded
                if (Object.keys(yielded).length > 0)
                    console.info("KeybindService: defaults unbound, their combination is the user's: "
                                 + Object.keys(yielded).map(a => a + " (" + yielded[a] + ")").join(", "))
                root.keybinds = merged
                root._writeFiles()
                root._ensureInclude()
            }
        }
    }

    // Unbind, in `merged`, every action the user has not set whose combination
    // an action they have set already holds. Returns action -> that action.
    function _yieldDefaults(merged, explicit) {
        const taken = {}
        for (const a of Object.keys(merged)) {
            const b = merged[a]
            if (explicit[a] && b && b.key) {
                const c = root._combo(b.mods, b.key)
                if (taken[c] === undefined) taken[c] = a
            }
        }
        const yielded = {}
        for (const a of Object.keys(merged)) {
            const b = merged[a]
            if (explicit[a] || !b || !b.key) continue
            const owner = taken[root._combo(b.mods, b.key)]
            if (owner !== undefined && owner !== a) {
                merged[a] = Object.assign({}, b, { mods: "", key: "" })
                yielded[a] = owner
            }
        }
        return yielded
    }
    function isYielded(action) { return root._yielded[action] !== undefined }
    // An edit makes the action the user's: it is saved as they left it.
    function _claim(action) {
        if (root._yielded[action] === undefined) return
        const y = Object.assign({}, root._yielded)
        delete y[action]
        root._yielded = y
    }

    // ── Save / Reload ─────────────────────────────────────────────────────────
    function save() {
        var out  = {}
        var defs = root._defaults
        var ks   = Object.keys(root.keybinds)
        for (var i = 0; i < ks.length; i++) {
            var k = ks[i]
            if (!defs[k]) continue
            if (root._yielded[k] !== undefined) continue   // the default, given way
            if (root.keybinds[k].mods !== defs[k].mods || root.keybinds[k].key !== defs[k].key)
                out[k] = { mods: root.keybinds[k].mods, key: root.keybinds[k].key }
        }
        var json = JSON.stringify(out, null, 2)
        _saveProc.command = ["bash", "-c",
            "mkdir -p \"$(dirname \"$2\")\" && printf '%s' \"$1\" > \"$2\"",
            "--", json, root._jsonPath]
        _saveProc.running = false
        _saveProc.running = true
        root._writeFiles()
    }

    // The exit code decides what happened. Before this it was never read: a
    // home directory the shell could not write to looked exactly like one it
    // could, the page cleared its draft, and the shortcuts came back at the
    // next login.
    property var _saveProc: Process {
        command: []
        running: false
        onExited: function(code, status) {
            var wasApply = root._writeIsApply
            var back     = root._rollback
            root._writeIsApply = false
            root._rollback     = null

            if (code === 0) {
                root.lastError = ""
                if (wasApply) {
                    root.staged = ({})
                    // Criterion 6: read the effective state back rather than
                    // assume the map in memory is what landed. The file is
                    // re-read and re-merged with the defaults, which is the
                    // same path a fresh session takes.
                    root.load()
                }
                root.applying = false
                return
            }

            // Refused. Put the map back where it was, so the shell is not
            // showing shortcuts the compositor has never been told about, and
            // leave `staged` exactly as the user left it.
            if (back !== null) {
                root.keybinds = back
                root._writeFiles()
            }
            root.lastError = "Could not write " + root._jsonPath
                             + " (exit " + code + "). Your changes are still staged."
            root.applying = false
        }
    }

    property var _reloadProc: Process {
        command: ["hyprctl", "reload"]
        running: false
    }

    // Brief delay lets the file writes flush before hyprctl re-reads them
    property var _reloadTimer: Timer {
        interval: 300
        repeat:   false
        onTriggered: {
            root._reloadProc.running = false
            root._reloadProc.running = true
        }
    }

    function reload() {
        // niri live-reloads its config (and any included file) on change, and has
        // no `hyprctl reload` — skip the Hyprland reload entirely.
        // Positive guard: `hyprctl reload` must not fire on niri OR on a
        // third compositor where isNiri is also false.
        if (!Compositor.isHyprland) return
        _reloadTimer.restart()
    }

    // Persist to disk and reload Hyprland in one call
    function saveAndReload() {
        save()
        reload()
    }

    // Applies a whole batch of staged edits at once: the merged map is written
    // and reloaded exactly once. Applying them one by one re-ran the generated
    // file writes (and, through unbindBinding, hyprctl reload) per edit, so a
    // single Save raced several bash processes on the same three files.
    // An entry with an empty key unbinds its action.
    function applyEdits(pending) {
        if (!pending) return
        if (root.applying) return
        var ks = Object.keys(pending)
        if (ks.length === 0) return

        var copy = Object.assign({}, root.keybinds)
        for (var i = 0; i < ks.length; i++) {
            var old = copy[ks[i]]
            if (!old) continue   // unknown action: nothing to merge into
            // An empty key is an unbind. Anything else for the switcher must be
            // a combo it can release on, whoever staged it.
            if (!KeybindText.comboOk(pending[ks[i]].mods || "", pending[ks[i]].key || "")) {
                root.lastError = "That is not a key the keybind files can hold."
                return
            }
            if (old.type === "switcher" && (pending[ks[i]].key || "") !== "") {
                var why = root._switcherProblem(pending[ks[i]].mods, pending[ks[i]].key)
                if (why !== "") { root.lastError = why; return }
            }
            root._claim(ks[i])
            copy[ks[i]] = Object.assign({}, old, {
                mods: (pending[ks[i]].mods || "").toUpperCase().trim(),
                key:  (pending[ks[i]].key  || "").toUpperCase().trim()
            })
        }

        // A duplicate surviving the merge is applied, not dropped: an A<->B swap
        // can only be expressed by staging both halves, and updateBinding()'s
        // per-action bail would silently discard one of them. Rows keep flagging
        // it through isDuplicate()/conflictsWith(); the log records it too.
        var combos = _comboMapOf(copy)
        var dupes  = Object.keys(combos).filter(function(c) { return combos[c].length > 1 })
        if (dupes.length > 0)
            console.warn("KeybindService: applied keybinds with duplicate combos:", dupes.join(", "))

        root._rollback     = root.keybinds
        root._writeIsApply = true
        root.applying      = true
        root.lastError     = ""
        root.keybinds      = copy
        saveAndReload()
    }

    // Re-read the saved file and merge it over the defaults. Used at startup
    // and again after a successful apply, so what the page shows is what is on
    // disk rather than what the page believes it put there.
    function load() {
        _loadProc.running = false
        _loadProc.running = true
    }

    // Updates in-memory only — does NOT persist.
    // Callers responsible for invoking saveAndReload() when ready.
    function updateBinding(action, newMods, newKey) {
        var old = root.keybinds[action]
        if (!old) return
        var m = newMods.toUpperCase().trim()
        var k = newKey.toUpperCase().trim()
        if (k === "" || !KeybindText.comboOk(m, k)) return
        if (root.conflictingAction(action, m, k) !== "") return
        var copy     = Object.assign({}, root.keybinds)
        copy[action] = Object.assign({}, old, { mods: m, key: k })
        root._claim(action)
        root.keybinds = copy
    }

    // Reset is always immediate — reverts to default and reloads right away
    function resetBinding(action) {
        var def = root._defaults[action]
        if (!def) return
        updateBinding(action, def.mods, def.key)
        saveAndReload()
    }

	// Allows the UI to explicitly unbind an action (or preserve installer unbinds)
    function unbindBinding(action) {
        if (!root.keybinds[action]) return
        
        var edit = {}
        edit[action] = { mods: "", key: "" }
        
        applyEdits(edit)   // one merge path, one write + reload
    }

    // ── File generation ───────────────────────────────────────────────────────
    property var _writeProc: Process { command: []; running: false }

    function _writeFiles() {
        var lua = _genLua()
        var kdl = _genKdl()

        // Both artifacts, so the bindings are already in place whichever session
        // the user picks at the greeter. Contents + paths go in as positional
        // args, never spliced into the script.
        //
        // The hyprlang .conf is no longer written. Hyprland 0.56.2 loads
        // hyprland.lua and never mentions a .conf beside it, so continuing to
        // write one would produce a file that looks current, is read by nothing,
        // and gives no error to say so.
        //
        // mkdir -p because ~/.config/hypr/rime may not exist yet: the
        // provisioner deliberately stopped pre-creating the generated modules
        // once hyprland.lua's loader learned to skip an absent one.
        // The rescue runs FIRST, and its exit status is ignored on purpose.
        //
        // rime/shell-keybinds.lua is not a file only this generator writes:
        // rime-hypr-migrate converts the user's old RimeShellKeybinds.conf and
        // writes the result there, because that is the only name `require` can
        // reach it by. Overwriting it whole on the next start is how a
        // migration that carefully preserved a hand-edited keybind loses it
        // anyway, without a word — P0-025's "no user custom keybind is
        // silently discarded", broken by the shell rather than by the
        // migration. See src/scripts/rime-keybinds-rescue.sh.
        //
        // ~/.config/hypr/rime is where it goes. The one exception is a machine
        // the rename has not finished with: while ~/.config/hypr/rime does not
        // exist and ~/.config/hypr/apex is still a real directory, the OS has
        // not moved Hyprland's modules yet, the user's hyprland.lua still
        // requires them from there, and a mkdir of hypr/rime here would make
        // that move refuse to run. So the module is written beside the others
        // in hypr/apex, and moves with them.
        _writeProc.command = ["bash", "-c",
            'lua="$3"; new="$(dirname "$3")"; old="$(dirname "$new")/apex"\n'  // rime-rename: keep (Hyprland's module directory before the rename)
            + '[ ! -e "$new" ] && [ -d "$old" ] && [ ! -L "$old" ] && lua="$old/$(basename "$3")"\n'
            + 'mkdir -p "$(dirname "$lua")" "$(dirname "$4")"\n'
            + 'bash "$5" "$lua" ' + root._luaMarker + ' || true\n'
            + 'printf %s "$1" > "$lua"\n'
            + 'printf %s "$2" > "$4"\n',
            "--", lua, kdl, root._luaPath, root._kdlPath, root._rescue]

        _writeProc.running = false
        _writeProc.running = true

        _applyLabwc()
    }

    // ── labwc ─────────────────────────────────────────────────────────────────
    // The fourth session. labwc has no IPC to push bindings over and no include
    // mechanism to append a generated file to, so its bindings cannot be written
    // as a fourth artifact next to the three above — they have to be spliced
    // into rc.xml, which needs an XML-aware edit that preserves the rest of a
    // file the user also owns.
    //
    // That is what /usr/libexec/rime-labwc-keybinds does. Until it existed, a
    // labwc user could rebind the launcher, watch the UI confirm it, and get
    // nothing: three files written, none of which labwc reads.
    //
    // Run unconditionally rather than only on labwc, matching the three above —
    // a user who edits shortcuts on Hyprland and later picks labwc at the
    // greeter should find them already applied.
    //
    // `test -x` first because the shell is a $HOME git checkout that updates
    // independently of the OS image the helper ships in. Without it, every save
    // on a machine running an older image logs a failed spawn.
    property var _labwcProc: Process {
        command: ["bash", "-c",
                  "test -x /usr/libexec/rime-labwc-keybinds "
                  + "&& exec /usr/libexec/rime-labwc-keybinds apply"]
        running: false
    }

    function _applyLabwc() {
        _labwcProc.running = false
        _labwcProc.running = true
    }

    // The binds the generated files get. A combination is written once: if
    // two actions hold it (a swap staged by hand, a hand-edited file), the one
    // the user set wins, then the first in the model. niri refuses a config
    // with a duplicate bind outright, and an included file takes the main
    // config down with it.
    function _bindWinners() {
        const owner = {}
        const ks = Object.keys(root.keybinds)
        for (const pass of [true, false]) {
            for (const k of ks) {
                const b = root.keybinds[k]
                if (!b || !b.key || (root._explicit[k] === true) !== pass) continue
                const c = root._combo(b.mods, b.key)
                if (owner[c] === undefined) owner[c] = k
            }
        }
        const win = {}
        for (const c of Object.keys(owner)) win[owner[c]] = true
        return win
    }

    function _grouped() {
        var groups = {}; var order = []
        var ks = Object.keys(root.keybinds)
        var win = root._bindWinners()
        for (var i = 0; i < ks.length; i++) {
            var k = ks[i]; var b = root.keybinds[k]
            if (!b || !b.key) continue
            if (!win[k]) {
                console.warn("KeybindService: " + k + " not written: its combination is "
                             + (b.mods ? b.mods + " + " : "") + b.key + ", which another action holds")
                continue
            }
            var g = b.group || "Other"
            if (!groups[g]) { groups[g] = []; order.push(g) }
            groups[g].push(Object.assign({ k: k }, b))
        }
        return { groups: groups, order: order }
    }

    // ── Hyprland dispatcher -> Lua ────────────────────────────────────────────
    // Every name checked against /usr/share/hypr/stubs/hl.meta.lua for the
    // Hyprland the image ships, not the wiki.
    //
    // These used to be emitted as `hl.dsp.exec_cmd("hyprctl dispatch <verb>")`:
    // the compositor spawning a shell to run a client that talks back to the
    // compositor, once per keypress, for something the Lua API does directly.
    // It also meant every window-management bind depended on hyprctl being on
    // PATH inside the session.
    //
    // hyprlang took one-letter directions (`movefocus, l`); the Lua dispatcher
    // spells them out.
    readonly property var _luaDirections: ({
        l: "left", r: "right", u: "up", d: "down"
    })

    // ── The window switcher's binds ───────────────────────────────────────────
    //
    // hold the modifier, tap the key, let go of the modifier. The release is
    // what commits, so it has to follow whichever modifier the user picked:
    // one release bind per keysym of that modifier (both hands), each with and
    // without SHIFT, because after the reverse chord the fingers rarely leave
    // both modifiers at the same instant. See rime-os rime/keybindings.lua for
    // why each flag is what it is.
    readonly property var _switcherHeld: ({
        ALT:   ["Alt_L", "Alt_R"],
        SUPER: ["Super_L", "Super_R"],
        CTRL:  ["Control_L", "Control_R"]
    })

    // Exactly one of ALT, SUPER or CTRL, no SHIFT (SHIFT is the reverse
    // direction), and a key. Anything else has no release to commit on, or two.
    function _switcherModifier(mods) {
        var parts = String(mods || "").toUpperCase().split("+")
            .map(function (p) { return p.trim() }).filter(function (p) { return p !== "" })
        if (parts.length !== 1) return ""
        return root._switcherHeld[parts[0]] ? parts[0] : ""
    }

    function _switcherProblem(mods, key) {
        if (String(key || "").trim() === "") return "The window switcher needs a key."
        var kl = String(key).trim().toLowerCase()
        if (kl === "escape" || kl === "return")
            return "Escape and Return cancel and commit the switcher, so they cannot be its key."
        if (root._switcherModifier(mods) === "")
            return "The window switcher needs exactly one of Alt, Super or Ctrl held "
                 + "(no Shift, no other modifier): letting go of it is what switches."
        return ""
    }

    // Every bind the switcher is, as {mods, key, verb, release}. Empty when the
    // combo is not a valid switcher (the caller falls back to the default).
    function _switcherBinds(mods, key) {
        var m = root._switcherModifier(mods)
        if (m === "" || String(key || "").trim() === "") return []
        var out = [
            { mods: m,            key: key,      verb: "next",   desc: "Window switcher" },
            { mods: m + " + SHIFT", key: key,    verb: "prev",   desc: "Window switcher (reverse)" },
            { mods: m,            key: "Escape", verb: "cancel", desc: "Cancel the window switcher", soft: true },
            { mods: m,            key: "Return", verb: "commit", desc: "Commit the window switcher", soft: true }
        ]
        var held = root._switcherHeld[m]
        for (var i = 0; i < held.length; i++) {
            out.push({ mods: m,             key: held[i], verb: "commit", release: true,
                       desc: "Commit the window switcher" })
            out.push({ mods: m + " + SHIFT", key: held[i], verb: "commit", release: true,
                       desc: "Commit the window switcher" })
        }
        return out
    }

    function _switcherOpts(b) {
        var o = b.release ? "release = true, non_consuming = true, transparent = true, "
              : b.soft    ? "non_consuming = true, transparent = true, " : ""
        return "{ " + o + "description = " + root._luaStr(b.desc) + " }"
    }

    // Every user-supplied combo goes through these (keybindText.js says why).
    function _luaStr(s) { return KeybindText.str(s) }

    // Returns the Lua dispatcher expression for a dispatch entry, or "" when
    // there is no equivalent — reported in the file rather than guessed at.
    function _luaDispatch(e) {
        var arg = e.arg || ""
        switch (e.dispatcher) {
        case "killactive":             return "hl.dsp.window.close()"
        case "fullscreen":             return "hl.dsp.window.fullscreen({ mode = " + (arg || "0") + " })"
        case "togglefloating":         return 'hl.dsp.window.float({ action = "toggle" })'
        case "pseudo":                 return "hl.dsp.window.pseudo()"
        case "layoutmsg":              return "hl.dsp.layout(" + root._luaStr(arg) + ")"
        case "togglespecialworkspace": return "hl.dsp.workspace.toggle_special(" + root._luaStr(arg || "special") + ")"
        case "movefocus":
            if (!root._luaDirections[arg]) return ""
            return "hl.dsp.focus({ direction = " + root._luaStr(root._luaDirections[arg]) + " })"
        case "movewindow":
            if (!root._luaDirections[arg]) return ""
            return "hl.dsp.window.move({ direction = " + root._luaStr(root._luaDirections[arg]) + " })"
        case "workspace":
            return "hl.dsp.focus({ workspace = " + (/^\d+$/.test(arg) ? arg : root._luaStr(arg)) + " })"
        case "movetoworkspace":
            return "hl.dsp.window.move({ workspace = " + (/^\d+$/.test(arg) ? arg : root._luaStr(arg)) + " })"
        }
        return ""
    }

    // Command variables, resolved. Matches _niriApps below — `$browser` is NOT
    // a browser name: rime-open-browser opens whichever browser the user has
    // set as default, which is the whole reason nothing in Rime hardcodes one.
    // This generator used to substitute `firefox` here while the niri and conf
    // paths used the helper, so a Hyprland user's SUPER+W ignored their own
    // default browser and every other session honoured it. `$terminal` is the
    // same idea for terminals: xdg-terminal-exec opens the user's default
    // (Settings → Misc → Default terminal), never a named emulator.
    // The Hyprland global-shortcut app id the untyped (IPC toggle) actions are
    // bound under, and the actions themselves: every default with no `type`.
    // _genLua binds `hl.dsp.global("rime-shell:<action>")` for exactly these,
    // and services/compositor/HyprlandBackend.qml registers a GlobalShortcut
    // for exactly these, so the two cannot list different actions.
    readonly property string globalAppId: "rime-shell"
    // Quickshell's key for this config's running instances
    // ($XDG_RUNTIME_DIR/quickshell/by-path/<this>): the md5 of shell.qml's
    // absolute path. src/scripts/shell-ipc.sh takes it from the keybind.
    readonly property string ipcPathId: Qt.md5(root._shellDir + "/shell.qml")
    readonly property var globalShortcutNames: Object.keys(root._defaults)
        .filter(function (k) { return !root._defaults[k].type }).sort()

    function _luaCommand(command) {
        return String(command)
            .replace("$terminal",    "/usr/libexec/rime-open-terminal")
            .replace("$browser",     "/usr/libexec/rime-open-browser")
            .replace("$fileManager", "thunar")
            .replace("$qsIpc",       "qs -p " + root._shellDir + " ipc call")
    }

    function _genLua() {
        var data = _grouped()

        var lines = [
            "-- ==============================================================================",
            "-- Rime Shell Keybinds",
            "-- " + root._luaMarker + " — rewritten in full every time the shell starts.",
            // The APEX shell's marker too. After a rollback to APEX, its
            // apex-keybinds-rescue.sh takes any shell-keybinds.lua without that
            // string for the user's and moves it into shell-keybinds-user.lua,
            // where this module then required itself (C stack overflow, every
            // bind registered dozens of times; measured in the VM rollback).
            "-- " + root._legacyLuaMarker + " as well, so an APEX shell after a rollback regenerates this file too.",  // rime-rename: keep (the marker the APEX shell's rescue looks for)
            "-- Edit the Keybinds page in Rime Settings, or put your own binds in",
            "-- shell-keybinds-user.lua beside it, which is required at the bottom of this file",
            "-- and is never regenerated.",
            "--",
            "-- Required by ~/.config/hypr/hyprland.lua as `rime.shell-keybinds`, and loaded",
            "-- after rime/keybindings.lua so these win.",
            "-- ==============================================================================",
            "",
            "local shell = " + root._luaStr(root._shellDir),
            "",
            "-- The prefix this module was required under: `rime.shell-keybinds` from",
            "-- ~/.config/hypr/rime, or `apex.shell-keybinds` from a hyprland.lua written",  // rime-rename: keep (the module name an APEX hyprland.lua requires)
            "-- before the rename. The Rime defaults and your own module are required",
            "-- under the SAME prefix, so a module hyprland.lua already loaded is found in",
            "-- package.loaded instead of being run a second time under the other name,",
            "-- which would register every default bind twice.",
            "local modname = ...",
            "",
            "-- Loaded under any other name, this is a stale copy that a shell which did not",
            "-- recognise it carried into shell-keybinds-user.lua. It does nothing: run, it",
            "-- would register every bind a second time and require that module from inside",
            "-- itself.",
            "if type(modname) == \"string\" and modname ~= \"shell-keybinds\"",
            "        and not modname:match(\"%.shell%-keybinds$\") then",
            "    return",
            "end",
            "local prefix = type(modname) == \"string\" and modname:match(\"^(.*)%.shell%-keybinds$\") or \"rime\"",
            "",
            "-- ==============================================================================",
            "-- RimeShell Capture Submap (Disables all normal binds during recording)",
            "-- ==============================================================================",
            "hl.define_submap(\"RimeShell_clean\", function()",
            "    -- Emergency exit in case the shell crashes during capture",
            "    hl.bind(\"CTRL + ESCAPE\", function()",
            "        hl.dispatch(hl.dsp.exec_cmd(\"notify-send 'RimeShell' 'Emergency Exit: Keybinds re-enabled.'\"))",
            "        hl.dispatch(hl.dsp.submap(\"reset\"))",
            "    end, { description = \"Emergency return to global submap\" })",
            "end)",
            "",
            "-- ==============================================================================",
            "-- Switch off the Rime default on every combo this file claims",
            "-- ==============================================================================",
            "-- hl.bind returns a handle with :set_enabled(false), and",
            "-- rime/keybindings.lua keeps one per default under a canonical combo key. So",
            "-- a combo bound here has its Rime default switched off first, and the key",
            "-- does ONE thing — Hyprland fires BOTH actions for a doubly-bound combo,",
            "-- which is how SUPER+Q once closed the window AND opened the launcher.",
            "--",
            "-- The hyprlang generator emitted an `unbind` line for every Rime default on",
            "-- every write, whether or not the user had touched it, because hyprlang could",
            "-- only remove a bind by key and had no way to disable one. disable() touches",
            "-- exactly the bind being replaced and is a no-op when there is nothing there.",
            "--",
            "-- pcall because a hand-written hyprland.lua need not load the Rime modules at",
            "-- all; without the Rime defaults there is nothing to disable and these binds",
            "-- stand alone.",
            "local ok, defaults = pcall(require, prefix .. \".keybindings\")",
            "local function claim(mods, key)",
            "    if ok and defaults and defaults.disable then defaults.disable(mods, key) end",
            "end",
            ""
        ]

        // ── Release the combo an action was moved OFF ────────────────────────
        //
        // Claiming the combo each bind now uses is only half of it. rime-os's
        // rime/keybindings.lua binds SUPER+T, SUPER+Q, SUPER+W, SUPER+E,
        // SUPER+L and both Print keys — the same actions this file owns. Rebind
        // Terminal from SUPER+T to SUPER+SHIFT+T and the loop below claims the
        // new combo, while SUPER+T keeps opening a terminal from the OS module.
        // Unbind it entirely and _grouped() emits nothing at all for it, so the
        // UI says the key is free and SUPER+T still fires.
        //
        // The hyprlang generator did not have this bug: it emitted an `unbind`
        // for every Rime default on every write, indiscriminately, because
        // hyprlang could not disable a bind by handle. Moving to disable() lost
        // the indiscriminate pass and did not replace it. This is the
        // replacement, and it is narrow: only defaults the user has actually
        // moved away from or switched off.
        const released = {}
        const defKeys = Object.keys(root._defaults)
        for (let di = 0; di < defKeys.length; di++) {
            const dk  = defKeys[di]
            const def = root._defaults[dk]
            if (!def || !def.key) continue
            const cur     = root.keybinds[dk]
            const curMods = cur ? (cur.mods || "") : ""
            const curKey  = cur ? (cur.key  || "") : ""
            if (curMods === (def.mods || "") && curKey === def.key) continue
            if (def.type === "switcher") {
                // The OS binds the whole set, not one combo. Every bind of the
                // default is switched off, then the current combo (if any) is
                // bound below under its own modifier.
                const dsb = root._switcherBinds(def.mods, def.key)
                lines.push("-- " + dk + " has moved off its default combo")
                for (let si = 0; si < dsb.length; si++)
                    lines.push("claim(" + root._luaStr(dsb[si].mods) + ", "
                               + root._luaStr(dsb[si].key) + ")")
                continue
            }
            const tag = (def.mods || "") + "|" + def.key
            if (released[tag]) continue
            released[tag] = true
            lines.push("-- " + dk + " has moved off its default combo")
            lines.push("claim(" + root._luaStr(def.mods || "") + ", "
                       + root._luaStr(def.key) + ")")
        }
        if (defKeys.length > 0) lines.push("")

        for (var gi = 0; gi < data.order.length; gi++) {
            var g = data.order[gi]
            lines.push("-- " + g)
            var entries = data.groups[g]
            for (var ei = 0; ei < entries.length; ei++) {
                var e = entries[ei]
                var combo = e.mods ? e.mods + " + " + e.key : e.key

                var expression
                if (e.type === "switcher") {
                    var sb = root._switcherBinds(e.mods, e.key)
                    if (sb.length === 0) {
                        lines.push("-- " + e.k + ": " + root._switcherProblem(e.mods, e.key)
                                   + " Falling back to the default.")
                        sb = root._switcherBinds(root._defaults[e.k].mods, root._defaults[e.k].key)
                    }
                    lines.push("local switcher = \"/usr/libexec/rime-switcher\"")
                    // Cancel, commit and the reverse chord are conveniences on
                    // top of next and the release. One another action already
                    // owns (SUPER+Escape is the power menu) is left to that
                    // action: Hyprland would fire both.
                    var taken = {}
                    for (var ti = 0; ti < data.order.length; ti++)
                        for (var tj = 0; tj < data.groups[data.order[ti]].length; tj++) {
                            var te = data.groups[data.order[ti]][tj]
                            if (te.k !== e.k) taken[root._combo(te.mods, te.key)] = true
                        }
                    for (var bi = 0; bi < sb.length; bi++) {
                        var b = sb[bi]
                        if (bi > 0 && !b.release && taken[root._combo(b.mods, b.key)]) {
                            lines.push("-- " + KeybindText.comment(b.verb + " on " + b.mods + " + " + b.key)
                                       + " is another action's; not bound here")
                            continue
                        }
                        lines.push("claim(" + root._luaStr(b.mods) + ", " + root._luaStr(b.key) + ")")
                        lines.push("hl.bind(" + root._luaStr(b.mods + " + " + b.key)
                                   + ", hl.dsp.exec_cmd(switcher .. \" " + b.verb + "\"), "
                                   + root._switcherOpts(b) + ")")
                    }
                    continue
                }
                if (e.type === "dispatch") {
                    expression = root._luaDispatch(e)
                    if (expression === "") {
                        // Recorded in the file rather than guessed at or
                        // silently skipped, the way the niri generator does it.
                        lines.push("-- " + e.k + ": no Lua equivalent of "
                                   + e.dispatcher + " " + (e.arg || ""))
                        continue
                    }
                } else if (e.type === "exec" && e.k.indexOf("app-") === 0) {
                    // An app launch posts Hyprland's custom event rime-launch
                    // first, then execs: `rime ui hypr-boost` answers the event
                    // with its bounded UI boost, so the app's start-up runs
                    // boosted on battery (rimed/rime/src/ui.rs, LAUNCH_EVENT).
                    // The same form as rime-os's rime/keybindings.lua, which
                    // these binds replace.
                    // Under pcall: a Hyprland without hl.dsp.event still
                    // starts the app.
                    expression = "function() pcall(function() hl.dispatch(hl.dsp.event(\"rime-launch\")) end) "
                                 + "hl.dispatch(hl.dsp.exec_cmd("
                                 + root._luaStr(root._luaCommand(e.command)) + ")) end"
                } else if (e.type === "exec") {
                    expression = "hl.dsp.exec_cmd(" + root._luaStr(root._luaCommand(e.command)) + ")"
                } else {
                    // A Hyprland global shortcut, not `exec_cmd("qs -p … ipc
                    // call <k> toggle")`. The exec form started a second
                    // quickshell process on every press only to deliver one IPC
                    // call: `qs --version` alone takes 26 ms on a 12th-gen i7,
                    // and the call took 33-46 ms of the 36-90 ms from the
                    // keypress to the launcher taking keys (measured on a
                    // headless compositor, 2026-12-14). `global` sends the press
                    // over the Wayland socket the shell already holds, to the
                    // GlobalShortcut services/compositor/HyprlandBackend.qml
                    // registers for every name in globalShortcutNames, which
                    // calls the same IpcHandler.toggle() the exec form reached. niri and
                    // labwc have no such protocol and keep the IPC call.
                    expression = "hl.dsp.global("
                                 + root._luaStr(root.globalAppId + ":" + e.k) + ")"
                }

                // `repeat` is hyprlang's bindel: repeats while held AND fires
                // with the screen locked or off. Volume and brightness are
                // useless without it. The old Lua provider dropped the flag
                // entirely and emitted a plain bind, so holding a volume key on
                // a Lua config stepped exactly once.
                var opts = e.repeat ? ", { locked = true, repeating = true }" : ""

                lines.push("claim(" + root._luaStr(e.mods) + ", " + root._luaStr(e.key) + ")")
                lines.push("hl.bind(" + root._luaStr(combo) + ", " + expression + opts + ")")
            }
            lines.push("")
        }

        // Last, so a combo the user bound themselves runs their action too.
        // pcall because the module usually does not exist — it is created only
        // when this generator finds a shell-keybinds.lua it did not write, and
        // `require` on a missing module is an error, not a nil.
        lines.push("-- ==============================================================================")
        lines.push("-- Your own binds")
        lines.push("-- ==============================================================================")
        lines.push("-- Anything you wrote yourself, or that rime-hypr-migrate carried over from")
        lines.push("-- the hyprlang RimeShellKeybinds fragment, was moved to " + root._userModule + ".lua")
        lines.push("-- so this file could be regenerated without discarding it. Loaded last.")
        lines.push("pcall(require, prefix .. " + root._luaStr("." + root._userModule) + ")")
        lines.push("")
        return lines.join("\n")
    }

    // _genConf is gone. It wrote the hyprlang fragment the seeded
    // hyprland.conf sourced, and emitted an `unbind` line for every Rime
    // default on every save because hyprlang had no way to disable one.
    // Hyprland 0.56.2 loads hyprland.lua and never mentions a .conf beside
    // it, so keeping the generator would have produced a file that looks
    // current, is read by nothing, and says nothing when it is ignored.

    // ── niri KDL generation ───────────────────────────────────────────────────
    // niri config is KDL. Bindings live in a top-level `binds { }` block; each
    // action is a node whose child is the action call. We use `spawn` with one
    // quoted token per argv element — niri spawns WITHOUT a shell, so this is
    // injection-safe by construction (no word-splitting, no interpolation).
    //
    // niri (v25.11+) supports `include`, and included files merge at the key
    // level with later definitions overriding — so the user adds a single
    // `include` line pointing at this file (documented in the header comment).

    // "SUPER + SHIFT" → ["Mod", "Shift"] (niri modifier tokens).
    function _modsToKdl(modsStr) {
        var out   = []
        var parts = modsStr.toUpperCase().split("+")
        for (var i = 0; i < parts.length; i++) {
            var p = parts[i].trim()
            if      (p === "SUPER") out.push("Mod")
            else if (p === "SHIFT") out.push("Shift")
            else if (p === "CTRL")  out.push("Ctrl")
            else if (p === "ALT")   out.push("Alt")
        }
        return out
    }

    // Escape a value for a KDL double-quoted string.
    function _kdlStr(s) {
        return String(s).replace(/\\/g, "\\\\").replace(/"/g, "\\\"")
    }

    // ── niri: what a Rime default becomes ────────────────────────────────────
    // Every name here was verified against the installed `niri msg action
    // --help` rather than remembered. A wrong verb is silent: niri rejects the
    // include and the user loses every binding in it, not just the bad one.
    //
    // Hyprland dispatcher -> niri action. `null` means niri has no equivalent,
    // and those bindings are reported in the generated file rather than dropped
    // without trace.
    readonly property var _niriActions: ({
        "killactive":     "close-window",
        "fullscreen":     "fullscreen-window",
        "togglefloating": "toggle-window-floating",
        // niri is column-based: left/right move between columns, up/down within
        // one. That is the honest mapping of Hyprland's directional focus onto a
        // scrolling layout, not an approximation.
        "movefocus":  ({ l: "focus-column-left",  r: "focus-column-right",
                         u: "focus-window-up",    d: "focus-window-down" }),
        "movewindow": ({ l: "move-column-left",   r: "move-column-right",
                         u: "move-window-up",     d: "move-window-down" }),
        "workspace":        "focus-workspace",
        "movetoworkspace":  "move-window-to-workspace",
        // No concept in a scrolling compositor.
        "pseudo":    null,
        "layoutmsg": null
    })

    // Hyprland config variables, resolved. niri spawns WITHOUT a shell, so an
    // unresolved `$browser` would be passed to execvp as a literal filename.
    readonly property var _niriApps: ({
        // Not a terminal name either: the user's default terminal, which
        // Settings → Misc → Default terminal writes (xdg-terminals.list).
        // rime-os's rime-open-terminal asks it for a new window when it
        // already runs in this session, and otherwise runs xdg-terminal-exec.
        "$terminal":    "/usr/libexec/rime-open-terminal",
        // Not a browser name: opens whichever browser the user has set as
        // default, the same reason hyprland.conf and labwc's rc.xml stopped
        // naming one.
        "$browser":     "/usr/libexec/rime-open-browser",
        "$fileManager": "thunar"
    })

    // Split a command into argv. niri spawns without a shell, so this is the
    // tokenisation the shell would otherwise do — and it is why the commands in
    // _defaults must stay free of quoting and pipes. They are, and the suite
    // asserts it.
    function _niriArgv(command) {
        var cmd = String(command).trim()
        var keys = Object.keys(root._niriApps)
        for (var i = 0; i < keys.length; i++) {
            if (cmd.indexOf(keys[i]) === 0)
                cmd = root._niriApps[keys[i]] + cmd.slice(keys[i].length)
        }
        if (cmd.indexOf("$") === 0) return null   // an unresolved variable
        var parts = cmd.split(/\s+/).filter(function (t) { return t !== "" })
        return parts.length > 0 ? parts : null
    }

    function _niriSpawn(argv) {
        var out = []
        for (var i = 0; i < argv.length; i++) out.push('"' + _kdlStr(argv[i]) + '"')
        return "spawn " + out.join(" ") + ";"
    }

    function _genKdl() {
        var sd   = root._shellDir
        var kp   = root._kdlPath
        var data = _grouped()

        var lines = [
            "// ==============================================================================",
            "// Rime Shell Keybinds (niri)",
            "// Auto-generated by Quickshell. Do not edit manually.",
            "//",
            "// niri supports config includes since v25.11. To load these bindings, add this",
            "// line at the TOP LEVEL of your ~/.config/niri/config.kdl (it live-reloads):",
            "//",
            "//     include \"" + kp + "\"",
            "//",
            "// Includes are positional and merge at the key level: place the line AFTER your",
            "// own binds { } block so these shell bindings win on conflicts (or before it to",
            "// let your own bindings win). On niri OLDER than v25.11 (no include support),",
            "// paste the binds { } block below into the binds { } block already in your",
            "// config.kdl instead.",
            "// ==============================================================================",
            "",
            "binds {"
        ]

        for (var gi = 0; gi < data.order.length; gi++) {
            var g = data.order[gi]
            lines.push("    // " + g)
            var entries = data.groups[g]
            for (var ei = 0; ei < entries.length; ei++) {
                var e = entries[ei]
                var combo = _modsToKdl(e.mods).concat([e.key]).join("+")

                // `if (e.type) continue` used to sit here, commented "native
                // compositor actions remain in niri's own config". It also
                // skipped every type: "exec" APP LAUNCH, so a niri session had
                // no SUPER+W, SUPER+T or SUPER+E at all — the shell popups
                // worked and the applications simply were not bound. An app
                // launch is a spawn, which niri does natively; the guard was
                // catching far more than it meant to.
                // The switcher is Hyprland's: niri keeps its own recent-windows
                // switcher, written after this block at its own fixed combo.
                if (e.type === "switcher") continue

                if (e.type === "exec") {
                    var argv = root._niriArgv(e.command)
                    if (!argv) { lines.push("    // " + e.k + ": command does not resolve on niri"); continue }
                    lines.push("    " + combo + " { " + root._niriSpawn(argv) + " }")
                    continue
                }

                if (e.type === "dispatch") {
                    var mapped = root._niriActions[e.dispatcher]
                    if (mapped === undefined || mapped === null) {
                        lines.push("    // " + e.k + ": no niri equivalent of " + e.dispatcher)
                        continue
                    }
                    var verb = (typeof mapped === "string") ? mapped : mapped[e.arg]
                    if (!verb) {
                        lines.push("    // " + e.k + ": no niri equivalent of "
                                   + e.dispatcher + " " + e.arg)
                        continue
                    }
                    // focus-workspace / move-window-to-workspace take the
                    // workspace as a positional reference; the rest take none.
                    var needsArg = (e.dispatcher === "workspace"
                                    || e.dispatcher === "movetoworkspace")
                    var act = needsArg ? (verb + ' "' + _kdlStr(e.arg) + '"') : verb
                    lines.push("    " + combo + " { " + act + "; }")
                    continue
                }

                // No type: a shell IPC toggle, written to the shell's own IPC
                // socket by src/scripts/shell-ipc.sh rather than by starting
                // `qs -p <shell> ipc call <action> toggle` (a Qt binary, 26 ms
                // before it does anything; 33-46 ms per press). The script
                // finds the socket under by-path/<md5 of shell.qml's path>,
                // Quickshell's own key, computed here once instead of per press,
                // and falls back to the qs call when it cannot deliver.
                var spawn = 'spawn "bash" "' + _kdlStr(sd + "/src/scripts/shell-ipc.sh") +
                            '" "' + root.ipcPathId + '" "' + _kdlStr(e.k) + '";'
                lines.push("    " + combo + " { " + spawn + " }")
            }
            lines.push("")
        }
        lines.push("}")

        // ── niri's own ALT+Tab ───────────────────────────────────────────────
        //
        // The Hyprland session binds Rime's window switcher; niri keeps its own
        // `recent-windows`, which has been a real hold-ALT-tap-Tab-release-ALT
        // switcher with MRU ordering and live previews since 25.11. The shell's
        // could not be given a hold-and-release there: it needs the compositor
        // to report the ALT RELEASE (a switcher surface that took keyboard
        // focus to see it itself would be taking focus off the window it is
        // about to activate), and niri has no release binding.
        //
        // Written out even though it is niri's DEFAULT, for the same reason
        // rime-os writes `cursor { no_warps = false }` into the Hyprland seed
        // when that too is the default: Rime's ALT+Tab must not be a thing a
        // later upstream release can change its mind about. Only the binds are
        // named; every other recent-windows setting is deliberately left at
        // niri's value rather than re-stated here where it would rot.
        //
        // niri merges included sections key by key and later definitions win,
        // so this overrides a `recent-windows` block above it in config.kdl
        // without disturbing settings it does not mention.
        lines.push("")
        lines.push("// niri's own Alt-Tab, pinned rather than inherited. See the note in")
        lines.push("// src/services/WindowSwitcherService.qml for why this session keeps it.")
        lines.push("recent-windows {")
        lines.push("    binds {")
        // Pinned at Alt+Tab on purpose: niri's switcher is niri's, so the
        // Window Switcher row in Settings moves Hyprland's and leaves this.
        lines.push("        Alt+Tab       { next-window; }")
        lines.push("        Alt+Shift+Tab { previous-window; }")
        lines.push("    }")
        lines.push("}")
        return lines.join("\n")
    }

    // ── Auto-include in hyprland configs ──────────────────────────────────────
    property var _includeProc: Process { command: []; running: false }

    function _ensureInclude() {
        // Hyprland only: make sure the user's hyprland.lua actually loads what
        // this service just wrote. niri users add the `include` line manually
        // (see the .kdl header comment) — we never rewrite config.kdl, to avoid
        // breaking pre-v25.11 niri.
        if (!Compositor.isHyprland) return

        // The Rime-seeded hyprland.lua already requires this module, so on an
        // Rime machine this is a no-op every time. It exists for a hyprland.lua
        // the user wrote themselves, or one from before the module existed.
        //
        // `require`, not `dofile`. The previous Lua branch appended
        // dofile("<absolute path>"), which worked but pinned the file to one
        // home directory and re-ran the chunk on every reload without going
        // through package.loaded. require resolves because Hyprland prepends the
        // config file's own directory to package.path — which is also why the
        // module had to move into ~/.config/hypr/rime to be nameable at all.
        //
        // Appended at the END so it loads after the Rime defaults, which is what
        // makes claim()/disable() reach a bind that already exists.
        // A home with no hyprland.lua gets NOTHING out of this, and would get
        // it silently: the module is written, nothing requires it, and the
        // Keybinds page looks like it worked. HyprlandBackend.checkHyprConfig() asks
        // the running Hyprland and posts a notice naming rime-hypr-migrate;
        // this is the same fact at the moment it matters, in the log.
        if (ShellState.hyprConfig === "no-config" || ShellState.hyprConfig === "not-lua") {
            console.warn("KeybindService: Hyprland is not running ~/.config/hypr/hyprland.lua ("
                         + ShellState.hyprConfig + "), so the generated keybinds are not "
                         + "loaded by anything. " + ShellState.hyprConfigFix)
        }

        _includeProc.command = ["bash", "-c", [
            "LUA=\"$HOME/.config/hypr/hyprland.lua\"",
            "[ -f \"$LUA\" ] || exit 0",
            // A hyprland.lua from before the rename requires the same module as
            // apex.shell-keybinds; appending the rime name to it would load the
            // generated binds twice.
            "grep -qE '(rime|apex)\\.shell-keybinds' \"$LUA\" && exit 0",  // rime-rename: keep (the name an APEX hyprland.lua uses)
            "grep -qE '(rime|apex)\\(\"shell-keybinds\"\\)' \"$LUA\" && exit 0",  // rime-rename: keep (the name an APEX hyprland.lua uses)
            "printf '\\n-- Rime Shell keybinds\\nrequire(\"rime.shell-keybinds\")\\n' >> \"$LUA\"",
        ].join("\n")]

        _includeProc.running = false
        _includeProc.running = true
    }

    Component.onCompleted: root.load()
}
