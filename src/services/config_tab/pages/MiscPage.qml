import QtQuick
import Quickshell
import Quickshell.Io
import "../../../"
import "../../../components"
import "../../../components/config"
// src/services — the module whose qmldir registers SystemStats, reached the
// same way DataPage reaches DiskService and MemService. Not "../../system":
// that directory holds pragma-Singleton services too, and the qmldir entry
// exists precisely to hand this type out.
import "../../"
import "../../../nexus"

// Config → Misc
//   • About — name, version, repo, config provider
//   • Default terminal — Ghostty or Alacritty (TerminalService, xdg-terminals.list)
//   • Agents — the one switch for everything about coding agents
//   • System — distro, kernel, WM, uptime, packages, hostname (SystemStats)
//   • Updates — release notes after an update; the rest is Config → Updates
//   • Shell — reload the Quickshell config
//   • Keybinds — reset every shortcut to default (two-click confirm)
//   • Reset — restore all appearance/layout settings (two-click confirm)
CfgScroll {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }   // P1-040: this output's sizes


    lifecycle: "live"
    lifecycleError: SettingsService.lastError

    // Set by SettingsHost (Nexus): "the Misc page is genuinely on screen".
    // Declared because SystemStats costs a subprocess and is refcounted on it;
    // PageRegistry marks this page needsScreen: true so both hosts bind it.
    property bool onScreen: false

    // ── Live version (git describe, else the packaged commit) ─────────────────
    // An installed shell has no .git (Rime OS vendors the tree without it), so
    // `git describe` prints nothing there. The packager writes the commit it
    // built from to <shellDir>/.rime-shell-commit; show its first 12 characters.
    property string version: "…"

    property var _verProc: Process {
        command: ["bash", "-c",
                  "git -C \"$1\" describe --tags --always 2>/dev/null || cut -c1-12 \"$1/.rime-shell-commit\" 2>/dev/null",
                  "--", Quickshell.shellDir]
        running: false
        stdout: SplitParser {
            onRead: function(line) { if (line.trim() !== "") root.version = line.trim() }
        }
    }

    // ── xdg-open helper ───────────────────────────────────────────────────────
    property var _openProc: Process { command: []; running: false }
    function openPath(p) {
        _openProc.command = ["bash", "-c", "xdg-open " + p + " & disown"]
        _openProc.running = false
        _openProc.running = true
    }

    // ── Wolfram AppID entry ───────────────────────────────────────────────────
    // Written once typing settles, so pasting a key does not rewrite the
    // credential file on every keystroke.
    property string _appIdDraft: ""
    Timer {
        id: appIdTimer
        interval: 700
        onTriggered: WolframService.setAppId(root._appIdDraft)
    }

    // ── Two-click confirm state ───────────────────────────────────────────────
    property bool _kbArmed: false
    Timer { id: kbTimer; interval: 2500; onTriggered: root._kbArmed = false }

    property bool _rsArmed: false
    Timer { id: rsTimer; interval: 2500; onTriggered: root._rsArmed = false }

    function resetShortcuts() {
        KeybindService.revertStaged()
        const fresh = {}
        for (const id of Object.keys(KeybindService._defaults)) {
            const d = KeybindService._defaults[id]
            fresh[id] = { mods: d.mods, key: d.key, label: d.label, group: d.group }
        }
        KeybindService.keybinds = fresh
        KeybindService.saveAndReload()
    }

    Component.onCompleted: _verProc.running = true

    Loader {
        width: parent.width
        visible: active
        active: SettingsLook.on
        sourceComponent: Component { MiscLook { onResetShortcuts: root.resetShortcuts() } }
    }
    Loader {
        width: parent.width
        visible: active
        active: !SettingsLook.on
        sourceComponent: Component {
            Column {
                width: parent ? parent.width : 0
                spacing: root.contentSpacing

                // ── About ─────────────────────────────────────────────────────────────────
                CfgSection {
                    title: "About"
                    first: true

                    Item {
                        width:  parent.width
                        height: 60

                        // Anchored rather than `x: 10` (roadmap P2-004): this Row has an
                        // intrinsic width, so an explicit x pins it to the LEFT of the pane
                        // in a right-to-left layout while the rows above and below it move.
                        // LayoutMirroring resolves anchors and cannot touch an x.
                        Row {
                            anchors.left:           parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 12

                            // The Drift mark in the live accent (src/components/RimeMark.qml).
                            RimeMark {
                                objectName: "aboutRimeMark"
                                width:      theme.px(36)
                                height:     Math.round(width * 36.194 / 44)
                                accent:     Theme.active
                                surface:    Theme.background
                                foreground: Theme.text
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 2

                                Text {
                                    text:        "Rime Shell"
                                    font.pixelSize: theme.fs(16)
                                    font.weight: Font.Medium
                                    color:       Theme.text
                                }
                                Text {
                                    text:        root.version + "  ·  Rime OS"
                                    font.pixelSize: theme.typeCaption
                                    color:       Theme.textSecondary
                                    font.family: Theme.fontMono
                                }
                            }
                        }
                    }

                    CfgRow {
                        label:       "Repository"
                        description: "github.com/AndreNijman/rime-shell"
                        CfgButton {
                            label: "Open"
                            icon:  "󰈺"
                            onClicked: root.openPath("https://github.com/AndreNijman/rime-shell")
                        }
                    }

                    // What the running Hyprland loaded, not a choice: Lua is its only
                    // config manager. Shown only on Hyprland, where it is a fact.
                    CfgRow {
                        visible:     Compositor.isHyprland
                        label:       "Hyprland config"
                        description: ShellState.hyprConfig === "ok" || ShellState.hyprConfig === "unknown"
                                     ? "" : ShellState.hyprConfigFix
                        hoverable:   false
                        Text {
                            // A value, not a command: CfgRow's readout treatment (UI/UX Phase 17).
                            text: ({ "ok": "hyprland.lua, Rime modules loaded",
                                     "unknown": "checking…",
                                     "no-config": "no hyprland.lua",
                                     "not-lua": "not a Lua config",
                                     "modules-missing": "Rime modules not loaded" })[ShellState.hyprConfig]
                                  || ShellState.hyprConfig
                            font.family: Theme.fontMono
                            font.pixelSize: theme.typeMono
                            color:       ShellState.hyprConfig === "ok" || ShellState.hyprConfig === "unknown"
                                         ? Theme.textSecondary : Theme.danger
                        }
                    }
                }

                // ── Default terminal ──────────────────────────────────────────────────────
                // Which terminal opens for SUPER+T, the right-click menu, a terminal app in
                // the launcher, and every search verb that needs one. Written to the
                // user's ~/.config/xdg-terminals.list, which xdg-terminal-exec reads before
                // the OS's list; the readout is what xdg-terminal-exec resolves afterwards
                // (TerminalService.qml), not what was asked for.
                CfgSection {
                    title: "Default terminal"

                    CfgRow {
                        id: termRow
                        label:       "Terminal"
                        description: "Opens for the Terminal shortcut, the desktop menu, terminal apps "
                                   + "and commands the shell runs for you. Your Ghostty or Alacritty "
                                   + "settings stay where they are."
                        plainText:   true
                        // Quiet while what resolves is what is selected; otherwise it names
                        // what actually opens (the read-back), and the warning below says why.
                        status:      TerminalService.busy ? ""
                                   : TerminalService.resolvedId === "" ? "none resolved"
                                   : TerminalService.current === termSeg.value ? ""
                                   : TerminalService.resolvedId
                        statusWarns: TerminalService.shadowed !== "" || TerminalService.error !== ""

                        CfgSegmented {
                            id: termSeg
                            objectName: "terminalChoice"
                            options: TerminalService.options.map(function (t) {
                                return TerminalService.installed(t.key)
                                    ? { "value": t.key, "label": t.name }
                                    : { "value": t.key, "label": t.name, "dimmed": true,
                                        "hint": t.name + " is not installed" }
                            })
                            value:   TerminalService.requested !== "" ? TerminalService.requested
                                                                      : TerminalService.current
                            enabled: !TerminalService.busy
                            onSelected: function (v) { TerminalService.setDefault(v) }
                        }
                    }

                    Text {
                        visible:  text !== ""
                        width:    parent.width
                        wrapMode: Text.WordWrap
                        textFormat: Text.PlainText
                        text:     TerminalService.error !== "" ? TerminalService.error : TerminalService.shadowed
                        color:    Theme.warning
                        font.pixelSize: theme.typeCaption
                    }
                }

                // ── Agents ────────────────────────────────────────────────────────────────
                CfgSection {
                    title: "Agents"

                    CfgRow {
                        resettable: typeof SettingsService.isDefault === "function" && !SettingsService.isDefault("agentsEnabled")
                        onResetClicked: SettingsService.reset("agentsEnabled")
                        label:       "Agent features"
                        description: "Show coding agents in the Dashboard, Settings, search and notifications"
                        CfgSwitch {
                            objectName: "agentFeaturesSwitch"
                            checked: SettingsService.agentsEnabled
                            onToggled: function(v) { SettingsService.set("agentsEnabled", v) }
                        }
                    }
                }

                // ── System ────────────────────────────────────────────────────────────────
                // Distro, kernel, WM, uptime, packages, hostname.
                //
                // Here rather than on the Data & Storage page or a new About panel: this is
                // the page that already answers "what am I running" — shell version, config
                // provider, detected compositor — and every row SystemStats prints is the
                // same question about the machine underneath. Data & Storage is live
                // telemetry with bars and controls; these are static identity facts, and
                // splitting the WM row from the Compositor section two sections below would
                // have put the same fact in two places on two pages.
                CfgSection {
                    title: "System"

                    // The subprocess runs only while this page is genuinely on screen.
                    // NOT `active: sysStats.visible` — an Item inside a hidden window
                    // reports visible: true, so that would mean "always". `onScreen` is
                    // bound by SettingsHost (Nexus) to window visibility AND page
                    // selection AND not-locked.
                    ServiceRef {
                        service: sysStats
                        active:  root.onScreen
                    }

                    Item {
                        width:  parent.width
                        height: sysStats.implicitHeight

                        // On the content edge with the rows around it (UI/UX Phase 17): it
                        // sat 10 px inside them.
                        SystemStats {
                            id: sysStats
                            width: parent.width
                        }
                    }
                }

                // ── Credits ─────────────────────────────────────────────────────────────
                CfgSection {
                    title: "Credits"

                    CfgRow {
                        label:       "Inspired by Brain_Shell"
                        description: "Originally derived from Brain_Shell by Brainitech (MIT)"
                        CfgButton {
                            label: "Open"
                            icon:  "󰈺"
                            onClicked: root.openPath("https://github.com/Brainitech/Brain_Shell")
                        }
                    }
                }

                // ── Compositor ────────────────────────────────────────────────────────────
                CfgSection {
                    title: "Compositor"

                    CfgRow {
                        label:     "Active"
                        hoverable: false
                        Text {
                            // The PRODUCT name, not the id. A user who has never heard of
                            // labwc still knows whether their windows float or tile, and
                            // that is the whole of what this row is for. Where the shell is
                            // running under something it has no adapter for, say so plainly
                            // rather than printing an empty label — `modeName` is "" there
                            // by design.
                            text:        (Compositor.modeName !== "" ? Compositor.modeName
                                                                     : "Not a compositor Rime supports")
                                         + (Compositor.overrideName === "" || Compositor.overrideIgnored
                                            ? "  ·  auto" : "  ·  override")
                            font.family: Theme.fontMono
                            font.pixelSize: theme.fs(11)
                            color:       Theme.active
                        }
                    }

                    Text {
                        width:    parent.width
                        // The old wording printed `Compositor.detected`, a raw id, and named
                        // only niri as the degrading target — which left a labwc user
                        // reading a sentence about two compositors that were not theirs and
                        // said nothing true about their own.
                        //
                        // EVERY CLAIM BELOW IS READ OFF THE CAPABILITY MAPS, and
                        // tests/check-compositor-naming.sh fails if a backend changes one
                        // of them without this sentence being revisited. As shipped:
                        // accentBorder, gaps, tilingLayout, keyboardInterception,
                        // screenShader and specialWorkspace are Hyprland's alone; overview
                        // is niri's alone; windowMove is false on labwc only; nightLight is
                        // true on all three, so it is deliberately NOT listed as degrading.
                        text:     "This tells the shell which compositor it is talking to. It does not switch compositor or change how windows are arranged: that is the session you pick at login, and the layout button in the bar. Auto follows what Rime detects at login; a pin only applies while that compositor is the one running. Hyprland is the only one the shell can give window gaps, an accent border, a layout indicator, a shader filter and a special workspace. niri has an overview the other two do not. On labwc the shell cannot move a window to another workspace."
                        font.pixelSize: theme.typeCaption
                        color:    Theme.textSecondary
                        wrapMode: Text.WordWrap
                    }
                    Item { width: parent.width; height: 8 }

                    Item {
                        width:  parent.width
                        height: compSeg.implicitHeight

                        CfgSegmented {
                            id: compSeg
                            width: parent.width
                            // VALUES ARE IDS AND MUST NOT BE TRANSLATED — setOverride
                            // writes them straight into config_Provider.json's `compositor`
                            // key and Compositor.isValidName is what accepts them. Only the
                            // labels are the product's words.
                            //
                            // labwc was missing from this list entirely while
                            // isValidName() has always accepted it and CompositorService
                            // has always loaded LabwcBackend.qml. So a labwc user could
                            // not pin their own compositor here at all, and an override set
                            // by hand in config_Provider.json left this control with no
                            // option matching its own `value` — nothing highlighted, and no
                            // way back to Auto except another hand edit.
                            options: [
                                { value: "auto",     label: "Auto"      },
                                { value: "hyprland", label: "Hyprland"  },
                                { value: "niri",     label: "niri"      },
                                { value: "labwc",    label: "labwc"     }
                            ]
                            // An ignored pin is not in effect, so Auto is what is running
                            // and Auto is what is lit; the note below says why. Choosing
                            // Auto again is what clears the pin from the file.
                            value: Compositor.overrideName === "" || Compositor.overrideIgnored
                                 ? "auto" : Compositor.overrideName
                            onSelected: function(v) { Compositor.setOverride(v) }
                        }
                    }
                    Text {
                        // A pin for a compositor that is not running used to win anyway,
                        // which pointed the whole shell at an adapter with nothing behind
                        // it (no workspace dots, no layout button, no overview). It is
                        // ignored now; this is where the user finds out it is still there.
                        visible:  Compositor.overrideIgnored
                        width:    parent.width
                        topPadding: 6
                        text:     "Pinned to " + Compositor.presentedName(Compositor.overrideName)
                                  + ", but this session is " + (Compositor.modeName !== "" ? Compositor.modeName : "another compositor")
                                  + ", so the pin is ignored. Choose Auto to clear it."
                        font.pixelSize: theme.typeCaption
                        color:    Theme.textSecondary
                        wrapMode: Text.WordWrap
                    }
                    Item { width: parent.width; height: 4 }
                }

                // ── Updates ───────────────────────────────────────────────────────────────
                CfgSection {
                    title: "Updates"

                    // rimeos.com spec §7.4. ReleaseService opens the page once, when it
                    // is published; off, a notification offers it instead.
                    CfgRow {
                        resettable: typeof SettingsService.isDefault === "function" && !SettingsService.isDefault("openReleaseNotes")
                        onResetClicked: SettingsService.reset("openReleaseNotes")
                        label:       "Open what's new after an update"
                        description: "After Rime updates, open that release's page on rimeos.com once"
                        CfgSwitch {
                            checked: SettingsService.openReleaseNotes
                            onToggled: function(v) { SettingsService.set("openReleaseNotes", v) }
                        }
                    }

                    // Rime has one updater, `sudo rime update`, and the shell is part of
                    // the image it updates. Its own git updater lived here and is gone.
                    CfgRow {
                        label:       "System updates"
                        description: "Whether a newer Rime is out, and what the last update changed"
                        CfgButton {
                            label: "Open Updates"
                            icon:  "󰚰"
                            onClicked: NexusState.page = "updates"
                        }
                    }
                }

                // ── Shell ─────────────────────────────────────────────────────────────────
                CfgSection {
                    title: "Shell"

                    CfgRow {
                        label:       "Reload shell"
                        description: "Reload the Quickshell config"
                        CfgButton {
                            label: "Reload"
                            icon:  "󰑐"
                            onClicked: LockKeeper.reload(true)
                        }
                    }
                }

                // ── Launcher ──────────────────────────────────────────────────────────────
                CfgSection {
                    title: "Launcher"

                    CfgRow {
                        label:       "Wolfram|Alpha AppID"
                        description: WolframService.configured
                            ? "Answers launcher queries that start with ?"
                            : "Free at developer.wolframalpha.com — without it, ? does arithmetic only"
                        CfgTextField {
                            text:        WolframService.appId
                            placeholder: "XXXXXX-XXXXXXXXXX"
                            onEdited:    function(t) { root._appIdDraft = t; appIdTimer.restart() }
                            onAccepted:  function(t) { appIdTimer.stop(); WolframService.setAppId(t) }
                        }
                    }
                }

                // ── Keybinds ──────────────────────────────────────────────────────────────
                CfgSection {
                    title: "Keybinds"

                    CfgRow {
                        label:       "Reset all shortcuts"
                        description: "Restore every keybind to its default"
                        CfgButton {
                            variant: "danger"
                            label:   root._kbArmed ? "Click to confirm" : "Reset"
                            onClicked: {
                                if (!root._kbArmed) {
                                    root._kbArmed = true
                                    kbTimer.restart()
                                } else {
                                    root._kbArmed = false
                                    // Reset goes past every change, including a draft the
                                    // Keybinds page is still holding. Leaving it staged
                                    // would mean the next Apply there put back exactly what
                                    // this button was pressed to remove.
                                    root.resetShortcuts()
                                }
                            }
                        }
                    }
                }

                // ── Reset ─────────────────────────────────────────────────────────────────
                CfgSection {
                    title: "Reset"

                    CfgRow {
                        label:       "Reset appearance & layout"
                        description: "Restore all sliders and toggles to defaults (keybinds and wallpaper are untouched)"
                        CfgButton {
                            variant: "danger"
                            label:   root._rsArmed ? "Click to confirm" : "Reset"
                            onClicked: {
                                if (!root._rsArmed) {
                                    root._rsArmed = true
                                    rsTimer.restart()
                                } else {
                                    root._rsArmed = false
                                    SettingsService.resetAll()
                                }
                            }
                        }
                    }
                }

                Item { width: parent.width; height: 10 }
            }
        }
    }
}
