pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../"
import "../nexus"
// WindowSwitcherService is exported by services/qmldir only. Without this the
// window-switcher target threw "WindowSwitcherService is not defined" on every
// call, so ALT+Tab did nothing from the day it landed (afcb4fd1): its suites
// stage their own IpcHandler and never reached this one.
// tests/check-singleton-imports.sh now fails a file that uses a singleton none
// of its imports export.
import "../services"

// ─────────────────────────────────────────────────────────────
// IpcManager — centralized entry point for all external IPC signals.
//
// Moving handlers here ensures that on multi-monitor setups (where 
// TopBar/PopupLayer are duplicated) only ONE handler reacts to a signal.
// ─────────────────────────────────────────────────────────────

QtObject {
    id: root

    // ── Dashboard Toggles ────────────────────────────────────

    // Which output the user is looking at, so a dashboard toggled by a keybind
    // opens on the monitor with focus rather than on all of them.
    //
    // The per-compositor answers moved into CompositorService: Hyprland has a
    // focused monitor, niri reports the output on the focused workspace, and
    // labwc reports the screens of the active toplevel. labwc got an answer out
    // of that move — it used to fall through to "the first screen", which is the
    // wrong monitor half the time on a two-monitor desk.
    function focusedScreenName() {
        const name = CompositorService.focusedOutput
        if (name !== "") return name

        // Nothing focused, or a compositor Rime has no adapter for.
        return Quickshell.screens.length > 0 ? Quickshell.screens[0].name : ""
    }

    // ── While the session is locked ──────────────────────────────────────────
    // Any program of this user can call the handlers below, and a shortcut can
    // reach them through the lock on some compositors. Until the lock is over
    // (LockState.sealed) none of them opens, changes or tells anything that is
    // behind it. What still works is what the lock itself, the idle timers, the
    // updater and the person at the keyboard need: lockscreen, idle, shell,
    // keyboard-layout (the password may need the other one), caffeine, every
    // close and cancel, stopping a recording, the microphone or a phone's
    // touchpad, and putting a display layout back.
    // tests/check-ipc-while-locked.js holds the list.
    readonly property string sealedAnswer: "locked"

    function toggleDashboard(page) {
        if (LockState.sealed) return
        if (Popups.anyOpen && !Popups.dashboardOpen) {
            Popups.closeAll()
            Popups.dashboardScreen = focusedScreenName()
            Popups.dashboardPage = page
            Popups.dashboardOpen = true
        } else if (Popups.dashboardOpen && DashboardLayout.pageOr(Popups.dashboardPage) !== page) {
            Popups.dashboardPage = page
        } else {
            var next = !Popups.dashboardOpen
            Popups.closeAll()
            if (next) {
                Popups.dashboardScreen = focusedScreenName()
                Popups.dashboardPage = page
            }
            Popups.dashboardOpen = next
        }
    }

    // ── The same toggles, without a process per press (Hyprland) ─────────────
    // A keybind used to reach every handler below as `qs -p <shell> ipc call
    // <target> toggle`: a second quickshell process per press, 26 ms of it just
    // starting the binary. On Hyprland the generated keybinds now send
    // `hl.dsp.global("rime-shell:<target>")` instead, and the GlobalShortcuts in
    // services/compositor/HyprlandBackend.qml (loaded only there) turn each
    // press into toggleTarget(<target>), which calls the handler `qs ipc call`
    // would have. niri and labwc keep the IPC call; nothing changes for them.
    function ipcToggleHandler(name) {
        for (const k in root) {
            const h = root[k]
            if (h && typeof h === "object" && h.target === name
                    && typeof h.toggle === "function")
                return h
        }
        return null
    }

    function toggleTarget(name) {
        const h = root.ipcToggleHandler(name)
        if (h === null) {
            console.warn("IpcManager: no IPC toggle for the shortcut " + name)
            return false
        }
        h.toggle()
        return true
    }

    // Keyboard layout: `qs ipc call keyboard-layout next|prev` (bind it to a key
    // on a compositor with no layout-switch binding of its own).
    property var keyboardLayout: IpcHandler {
        target: "keyboard-layout"
        function next() { KeyboardLayoutService.next() }
        function prev() { KeyboardLayoutService.prev() }
    }

    property var dashboardHome: IpcHandler {
        target: "dashboard-home"
        function toggle() { root.toggleDashboard("home") }
    }

    property var dashboardStats: IpcHandler {
        target: "dashboard-stats"
        function toggle() { root.toggleDashboard("stats") }
    }

    // The agent targets keep their names while agent features are off, so a
    // keybind or script that calls one still finds it: it does nothing and
    // answers with this.
    readonly property string agentsOff: "agent features are off (Settings → Misc → Agent features)"

    property var dashboardAgents: IpcHandler {
        target: "dashboard-agents"
        function toggle(): string {
            if (LockState.sealed) return root.sealedAnswer
            if (!SettingsService.agentsEnabled) return root.agentsOff
            root.toggleDashboard("agents")
            return ""
        }
    }

    property var dashboardKanban: IpcHandler {
        target: "dashboard-kanban"
        function toggle() { root.toggleDashboard("kanban") }
    }

    property var dashboardPhone: IpcHandler {
        target: "dashboard-phone"
        function toggle() { root.toggleDashboard("phone") }
    }

    property var dashboardLauncher: IpcHandler {
        target: "dashboard-launcher"
        function toggle() { root.toggleDashboard("launcher") }
    }

    // A compatibility name, kept on purpose (UI/UX Phase 19). It opened the
    // Dashboard's Config tab, a second host of the whole settings app; that tab
    // is gone and settings have one home. SUPER+C and rime-os's keybind helper
    // (files/system/libexec/rime-labwc-keybinds maps this action to "settings")
    // still call this target, and user keybinds.json files name it, so it stays
    // and opens Nexus.
    property var dashboardConfig: IpcHandler {
        target: "dashboard-config"
        function toggle() {
            if (LockState.sealed) return
            Popups.dashboardOpen = false
            NexusState.toggle("", root.focusedScreenName())
        }
    }

    // ── Nexus (standalone settings window) ───────────────────
    // Deliberately not routed through Popups: Nexus is a window you leave open
    // while you work, and Popups.closeAll() is wired to click-outside and to
    // compositor focus changes, which would close it constantly.
    //
    // `page` is optional on every function so a bare `nexus toggle` works as a
    // single keybind, while `nexus open keybinds` jumps straight to a page.
    property var nexus: IpcHandler {
        target: "nexus"

        function open(page: string): string {
            if (LockState.sealed) return root.sealedAnswer
            if (page !== "" && !PageRegistry.has(page))
                return "unknown page: " + page + " (try: " + root.nexusPageIds() + ")"
            NexusState.openAt(page, root.focusedScreenName())
            return "nexus open at " + NexusState.page
        }

        function close(): string {
            NexusState.close()
            return "nexus closed"
        }

        function toggle(page: string): string {
            if (LockState.sealed) return root.sealedAnswer
            if (page !== "" && !PageRegistry.has(page))
                return "unknown page: " + page + " (try: " + root.nexusPageIds() + ")"
            NexusState.toggle(page, root.focusedScreenName())
            return NexusState.open ? "nexus open at " + NexusState.page : "nexus closed"
        }

        // So `rime shell nexus --list` and tab-completion have a source of
        // truth that cannot drift from the registry.
        function pages(): string {
            return root.nexusPageIds()
        }
    }

    function nexusPageIds() {
        const ids = []
        for (const p of PageRegistry.pages)
            ids.push(p.id)
        return ids.join(" ")
    }

    // ── Display transactions ─────────────────────────────────
    // The one settings domain that can take away the pointer you would use to
    // fix it. The dialog is now built on every output so it survives the apply
    // that raised it, but "every output" is still every output the compositor
    // has left — and if that set is empty or unreadable, the only remaining way
    // to answer is from a TTY:
    //
    //     rime shell display status
    //     rime shell display revert
    //
    // Deliberately not a second implementation of the transaction: every verb
    // is the same call the dialog's buttons make.
    property var display: IpcHandler {
        target: "display"

        /// name field value — stage one change, exactly as the page does.
        function set(name: string, field: string, value: string): string {
            if (LockState.sealed) return root.sealedAnswer
            if (name === "" || field === "")
                return "usage: display set <output> <field> <value>"
            let v = value
            if (value === "true")  v = true
            else if (value === "false") v = false
            else if (value !== "" && !isNaN(Number(value)) && field !== "transform")
                v = Number(value)
            DisplayService.stage(name, field, v)
            return DisplayService.dirty ? "staged " + name + " " + field + "=" + value
                                        : "no output called " + name
        }

        function apply(): string {
            if (LockState.sealed) return root.sealedAnswer
            if (DisplayService.pending)
                return "a display change is already waiting to be confirmed"
            if (!DisplayService.dirty)
                return "nothing staged"
            DisplayService.apply()
            return "applying"
        }

        function keep(): string {
            if (LockState.sealed) return root.sealedAnswer
            if (!DisplayService.pending) return "nothing to keep"
            DisplayService.confirm()
            return "kept"
        }

        function revert(): string {
            DisplayService.revertApplied()
            return "reverted"
        }

        /// Everything a person on a TTY needs before deciding, in one line.
        function status(): string {
            if (LockState.sealed) return root.sealedAnswer
            const bits = []
            bits.push(DisplayService.pending
                ? "waiting " + DisplayService.confirmSeconds + "s"
                : "idle")
            bits.push(DisplayService.dirty ? "staged" : "clean")
            if (DisplayService.confirmScreen !== "")
                bits.push("dialog on " + DisplayService.confirmScreen)
            if (DisplayService.lastError !== "")
                bits.push("error: " + DisplayService.lastError)
            if (DisplayService.lastNotice !== "")
                bits.push("note: " + DisplayService.lastNotice)
            return bits.join(" | ")
        }

        function refresh(): string {
            if (LockState.sealed) return root.sealedAnswer
            DisplayService.refresh()
            return "re-reading the outputs"
        }
    }

    // ── Agents & Workspaces help (§43) ───────────────────────
    // The guide's own "Keys and commands" section prints these lines, so a user
    // who dismissed the first-run card has a documented way to get it back and
    // a keybind target for the guide itself.
    //
    // `toggle` takes nothing and `open` takes a section, because quickshell
    // requires every declared argument at the call site: `ipc call agent-help
    // open` with no argument is refused, not defaulted. One verb per arity is
    // the only shape that gives a keybind a bare command AND gives the guide a
    // way to jump to a page.
    //
    // Both pull the Agents tab up with them. A guide floating over the Home
    // page would explain a list the user cannot see.
    property var agentHelp: IpcHandler {
        target: "agent-help"

        function toggle(): string {
            if (LockState.sealed) return root.sealedAnswer
            if (!SettingsService.agentsEnabled) return root.agentsOff
            if (AgentHelp.panelOpen) {
                AgentHelp.close()
                return "agent help closed"
            }
            return root.openAgentHelp(AgentHelp.section)
        }

        function open(section: string): string {
            if (LockState.sealed) return root.sealedAnswer
            return root.openAgentHelp(section)
        }

        function close(): string {
            if (!SettingsService.agentsEnabled) return root.agentsOff
            AgentHelp.close()
            return "agent help closed"
        }

        // Permanent, and the one call the first-run card's button makes.
        function dismiss(): string {
            if (LockState.sealed) return root.sealedAnswer
            if (!SettingsService.agentsEnabled) return root.agentsOff
            AgentHelp.dismissOnboarding()
            return "first-run card dismissed"
        }

        function reset(): string {
            if (LockState.sealed) return root.sealedAnswer
            if (!SettingsService.agentsEnabled) return root.agentsOff
            AgentHelp.resetOnboarding()
            return "first-run card restored"
        }

        function state(): string {
            if (LockState.sealed) return root.sealedAnswer
            if (!SettingsService.agentsEnabled) return root.agentsOff
            return (AgentHelp.panelOpen ? "guide open at " + AgentHelp.section : "guide closed")
                 + ", first-run card "
                 + (AgentHelp.showOnboarding ? "shown" : "dismissed")
        }

        function sections(): string {
            if (!SettingsService.agentsEnabled) return root.agentsOff
            return root.agentHelpSections()
        }
    }

    function openAgentHelp(section) {
        if (!SettingsService.agentsEnabled) return root.agentsOff
        const id = (section === undefined || section === null) ? "" : String(section)
        if (id !== "" && !agentHelpHas(id))
            return "unknown section: " + id + " (try: " + agentHelpSections() + ")"
        if (!Popups.dashboardOpen || Popups.dashboardPage !== "agents")
            toggleDashboard("agents")
        AgentHelp.open(id)
        return "agent help open at " + AgentHelp.section
    }

    // Asked of the content singleton rather than listed here, so the ids the
    // IPC accepts cannot drift from the sections the guide draws.
    function agentHelpSections() {
        const ids = []
        for (const s of AgentHelpContent.sections)
            ids.push(s.id)
        return ids.join(" ")
    }

    function agentHelpHas(id) {
        for (const s of AgentHelpContent.sections)
            if (s.id === id) return true
        return false
    }

    // ── Audio Toggles ────────────────────────────────────────

    property var audioOut: IpcHandler {
        target: "audioOut-toggle"
        function toggle() {
            if (LockState.sealed) return
            if(Popups.anyOpen && !Popups.audioOpen) {
                Popups.closeAll()
                Popups.audioPage = "output"
                Popups.audioOpen = true
            } else if (Popups.audioOpen && Popups.audioPage != "output") {
                Popups.audioPage = "output"
            } else {
                var next = !Popups.audioOpen
                Popups.closeAll()
                Popups.audioOpen = next
                if (next) Popups.audioPage = "output"
            }
        }
    }

    property var audioMix: IpcHandler {
        target: "audioMix-toggle"
        function toggle() {
            if (LockState.sealed) return
            if(Popups.anyOpen && !Popups.audioOpen) {
                Popups.closeAll()
                Popups.audioPage = "mixer"
                Popups.audioOpen = true
            } else if (Popups.audioOpen && Popups.audioPage != "mixer") {
                Popups.audioPage = "mixer"
            } else {
                var next = !Popups.audioOpen
                Popups.closeAll()
                Popups.audioOpen = next
                if (next) Popups.audioPage = "mixer"
            }
        }
    }

    property var audioIn: IpcHandler {
        target: "audioIn-toggle"
        function toggle() {
            if (LockState.sealed) return
            if(Popups.anyOpen && !Popups.audioOpen) {
                Popups.closeAll()
                Popups.audioPage = "input"
                Popups.audioOpen = true
            } else if (Popups.audioOpen && Popups.audioPage != "input") {
                Popups.audioPage = "input"
            } else {
                var next = !Popups.audioOpen
                Popups.closeAll()
                Popups.audioOpen = next
                if (next) Popups.audioPage = "input"
            }
        }
    }

    // ── Network Toggles ──────────────────────────────────────

    property var wifiToggle: IpcHandler {
        target: "wifi-toggle"
        function toggle() {
            if (LockState.sealed) return
            if(Popups.anyOpen && !Popups.networkOpen) {
                Popups.closeAll()
                Popups.networkPage = "wifi"
                Popups.networkOpen = true
            } else if (Popups.networkOpen && Popups.networkPage != "wifi") {
                Popups.networkPage = "wifi"
            } else {
                var next = !Popups.networkOpen
                Popups.closeAll()
                Popups.networkOpen = next
                if (next) Popups.networkPage = "wifi"
            }
        }
    }

    property var btToggle: IpcHandler {
        target: "bluetooth-toggle"
        function toggle() {
            if (LockState.sealed) return
            if(Popups.anyOpen && !Popups.networkOpen) {
                Popups.closeAll()
                Popups.networkPage = "bluetooth"
                Popups.networkOpen = true
            } else if (Popups.networkOpen && Popups.networkPage != "bluetooth") {
                Popups.networkPage = "bluetooth"
            } else {
                var next = !Popups.networkOpen
                Popups.closeAll()
                Popups.networkOpen = next
                if (next) Popups.networkPage = "bluetooth"
            }
        }
    }

    property var vpnToggle: IpcHandler {
        target: "vpn-toggle"
        function toggle() {
            if (LockState.sealed) return
            if(Popups.anyOpen && !Popups.networkOpen) {
                Popups.closeAll()
                Popups.networkPage = "vpn"
                Popups.networkOpen = true
            } else if (Popups.networkOpen && Popups.networkPage != "vpn") {
                Popups.networkPage = "vpn"
            } else {
                var next = !Popups.networkOpen
                Popups.closeAll()
                Popups.networkOpen = next
                if (next) Popups.networkPage = "vpn"
            }
        }
    }

    property var hotspotToggle: IpcHandler {
        target: "hotspot-toggle"
        function toggle() {
            if (LockState.sealed) return
            if(Popups.anyOpen && !Popups.networkOpen) {
                Popups.closeAll()
                Popups.networkPage = "hotspot"
                Popups.networkOpen = true
            } else if (Popups.networkOpen && Popups.networkPage != "hotspot") {
                Popups.networkPage = "hotspot"
            } else {
                var next = !Popups.networkOpen
                Popups.closeAll()
                Popups.networkOpen = next
                if (next) Popups.networkPage = "hotspot"
            }
        }
    }

    // ── Misc Toggles ─────────────────────────────────────────

    // The quick controls (volume, brightness) otherwise open only on hovering
    // the right strip — no route at all from a keyboard. This is one for a
    // keybind, and the one the headless capture harness uses.
    property var quick: IpcHandler {
        target: "quick-toggle"
        function toggle() {
            if (LockState.sealed) return
            var next = !Popups.quickOpen
            Popups.closeAll()
            Popups.quickOpen = next
        }
    }

    // Any panel of the new top bar by its name (bar/panels/*.js), for a
    // shortcut: the way to those that have no call of their own.
    property var bar: IpcHandler {
        target: "bar-panel"
        function toggle(name: string): string {
            if (LockState.sealed) return root.sealedAnswer
            if (!Popups.barPanels[name]) return "no panel " + name + "; there are: " + Object.keys(Popups.barPanels).join(", ")
            const next = Popups.barPanel === name ? "" : name
            Popups.closeAll()
            Popups.barPanel = next
            return next === "" ? "closed" : "open"
        }
    }

    property var notification: IpcHandler {
        target: "notification-toggle"
        function toggle() {
            if (LockState.sealed) return
            var next = !Popups.notificationsOpen
            Popups.closeAll()
            Popups.notificationsOpen = next
        }
    }

    // The battery pane the bar's battery icon opens (popups/BatteryPane.qml).
    property var battery: IpcHandler {
        target: "battery-toggle"
        // No battery, no pane: the bar hides the icon on such a machine, and
        // the keybind does the same nothing rather than open a pane with no
        // battery to describe.
        function toggle() {
            if (LockState.sealed) return
            if (!ShellState.hasBattery) { Popups.batteryOpen = false; return }
            var next = !Popups.batteryOpen
            Popups.closeAll()
            Popups.batteryOpen = next
        }
    }

    // Desktop right-click menu. `open` rather than `toggle` for the mousebind
    // path: a second right-click should reposition the menu at the new cursor
    // position, not dismiss it, which is what every desktop does.
    property var contextMenu: IpcHandler {
        target: "context-menu"
        function open() {
            if (LockState.sealed) return
            if (Popups.contextMenuOpen) {
                // Force the popup to re-read the pointer position.
                Popups.contextMenuOpen = false
                reopen.restart()
            } else {
                Popups.closeAll()
                Popups.contextMenuOpen = true
            }
        }
        function toggle() {
            if (LockState.sealed) return
            var next = !Popups.contextMenuOpen
            Popups.closeAll()
            Popups.contextMenuOpen = next
        }
        function close() { Popups.contextMenuOpen = false }
    }

    property var reopen: Timer {
        interval: 1
        onTriggered: { if (LockState.sealed) return; Popups.closeAll(); Popups.contextMenuOpen = true }
    }

    // ── ALT+Tab window switcher ──────────────────────────────────────────────
    //
    // Four functions on one target, because they are four operations on one
    // piece of state and the shell has to see them in the order the keyboard
    // produced them.
    //
    // `commit` and `cancel` arrive from a keybind on the ALT *release*, which
    // the compositor fires every time anybody lets go of ALT — see
    // WindowSwitcherService for why the release is a compositor binding and not
    // a keyboard grab. /usr/libexec/rime-switcher filters the closed case out
    // before this is reached, so a call getting here is nearly always real; the
    // service still returns quietly when nothing is open, because "nearly
    // always" is not "always" and a stale flag file must not produce an error.
    //
    // Each returns a string so `rime shell switcher …` has something to print
    // and, more usefully, so a test can drive the switcher over IPC and read
    // back what it did.
    property var windowSwitcher: IpcHandler {
        target: "window-switcher"

        function next(): string {
            if (LockState.sealed) return root.sealedAnswer
            WindowSwitcherService.next()
            return root._switcherState()
        }
        function prev(): string {
            if (LockState.sealed) return root.sealedAnswer
            WindowSwitcherService.prev()
            return root._switcherState()
        }
        function commit(): string {
            if (LockState.sealed) return root.sealedAnswer
            const was = WindowSwitcherService.labelFor(WindowSwitcherService.selected)
            WindowSwitcherService.commit()
            return was === "" ? "closed" : "activated " + was
        }
        function cancel(): string {
            WindowSwitcherService.cancel()
            return "closed"
        }
    }

    function _switcherState() {
        if (!WindowSwitcherService.open) return "closed"
        return "open " + (WindowSwitcherService.index + 1)
            + "/" + WindowSwitcherService.entries.length
            + " " + WindowSwitcherService.labelFor(WindowSwitcherService.selected)
    }

    property var clipboard: IpcHandler {
        target: "clipboard-toggle"
        function toggle() {
            if (LockState.sealed) return
            var next = !Popups.clipboardOpen
            Popups.closeAll()
            Popups.clipboardOpen = next
        }
    }

    // The notepad: `notepad-toggle toggle` is the shortcut (open it on the
    // focused output; give the keys back to a pad that is on screen without
    // them; close a pad that has them). open and close for scripts.
    property var notepad: IpcHandler {
        target: "notepad-toggle"
        function toggle() {
            if (LockState.sealed) return
            if (!NotepadState.open) Popups.closeAll()
            NotepadState.toggle(root.focusedScreenName())
        }
        function open(): string {
            if (LockState.sealed) return root.sealedAnswer
            Popups.closeAll()
            NotepadState.openAt(root.focusedScreenName())
            return "notepad open on " + NotepadState.effectiveScreen
        }
        function close(): string {
            NotepadState.close()
            return "notepad closed"
        }
        function state(): string {
            if (LockState.sealed) return root.sealedAnswer
            return NotepadState.open ? (NotepadState.holding ? "open" : "resting") : "closed"
        }
        // Whether the note is safely on disk: "saved", "unsaved: <why>" (a
        // write failed and is being retried), "unreadable: <why>" (the saved
        // note could not be read, so nothing is written), "loading", or ""
        // before the first open.
        function saved(): string {
            if (LockState.sealed) return root.sealedAnswer
            if (NotepadState.loadState === "error") return "unreadable: " + NotepadState.loadError
            if (NotepadState.loadState === "newer") return "newer: " + NotepadState.loadError
            if (NotepadState.saveError !== "") return "unsaved: " + NotepadState.saveError
            return NotepadState.ready ? "saved" : NotepadState.loadState
        }
        // Kept copies of notes that could not be read; the pad's Discard does
        // the same as discardKept.
        function kept(): int {
            if (LockState.sealed) return 0
            return NotepadState.unreadableCopies
        }
        function discardKept(): void {
            if (LockState.sealed) return
            NotepadState.discardKept()
        }
    }

    property var wallpaper: IpcHandler {
        target: "wallpaper-toggle"
        function toggle() {
            if (LockState.sealed) return
            var next = !Popups.wallpaperOpen
            Popups.closeAll()
            Popups.wallpaperOpen = next
        }
    }

    property var archMenu: IpcHandler {
        target: "PowerMenu-toggle"
        function toggle() {
            if (LockState.sealed) return
            var next = !Popups.archMenuOpen
            Popups.closeAll()
            Popups.archMenuOpen = next
        }
    }

    property var screenRec: IpcHandler {
        target: "screenrec-on"
        function toggle() {
            if (ScreenRecService.recording) {
                 ScreenRecService.stopRecording()
             } else if (LockState.sealed) {
                 return
             } else if (ShellState.screenRecord) {
                 ScreenRecService.cancelSetup()
             } else {
                 Popups.closeAll()
                 ShellState.screenRecord = true
             }
        }
    }

    // ── Workspace overview (SUPER+Tab) ───────────────────────────────────────
    // Rime's own where the compositor gives it what the grid needs: workspaces
    // in fixed slots, windows with geometry, and their live pictures — Hyprland.
    // niri draws an overview of its own, so the same key asks for that one; on
    // labwc there is neither and the key does nothing (rime-os's labwc keybind
    // generator does not carry this action).
    readonly property bool overviewSupported:
        CompositorService.can.workspaces && CompositorService.can.windowGeometry
        && CompositorService.can.windowPreview && CompositorService.workspaceSlots > 0
    // The new top bar's own shows what the compositor can tell, on niri and labwc
    // too (bar/panels/OverviewPanel.qml).
    readonly property bool _barOverview: Popups.barPanels.overview !== undefined && CompositorService.can.workspaces
    function toggleOverview() {
        if (LockState.sealed) return
        if (!root.overviewSupported && !root._barOverview) {
            CompositorService.toggleOverview()
            return
        }
        const next = !Popups.overviewOpen
        Popups.closeAll()
        if (next) Popups.overviewScreen = focusedScreenName()
        Popups.overviewOpen = next
    }
    property var overview: IpcHandler {
        target: "overview-toggle"
        function toggle() { root.toggleOverview() }
        function open(): string {
            if (LockState.sealed) return root.sealedAnswer
            if (!Popups.overviewOpen) root.toggleOverview()
            return Popups.overviewOpen ? "open on " + Popups.overviewScreen : "not supported here"
        }
        function close() { Popups.overviewOpen = false }
    }

    // FocusMode is a singleton, not QuickSettings: the dashboard builds that
    // page only when it is first shown, and SUPER+B did nothing before then.
    property var focusMode: IpcHandler {
        target: "focus-toggle"
        function toggle() {
            if (LockState.sealed) return
            FocusMode.toggle()
        }
        // "on" / "off", and whether a press is waiting for the gaps to settle.
        function state(): string {
            if (LockState.sealed) return root.sealedAnswer
            return (ShellState.focusMode ? "on" : "off") + (FocusMode.queued ? " queued" : "")
        }
    }

    // ── Push-to-talk (roadmap P1-023, ROADMAP.md §8.2) ───────────────────────
    //
    // This handler IS the "compositor-neutral global route". The three
    // compositors Rime ships have three different keybind formats and no
    // common input path — NiriBackend.qml:69 records that niri has no runtime
    // keybind capture at all, so a shell-side grab was never an option — but
    // all three can run a command, and every shell-side action already reaches
    // the running shell this way. So the neutrality is here, at the far end of
    // one `qs ipc call`, rather than in three input adapters.
    //
    // A toggle rather than hold-to-talk, and that is a compositor fact:
    // Hyprland has `bindr` and labwc has `onRelease="yes"`, niri 26.04 has no
    // release bind of any kind. Hold would have worked on two of the three the
    // acceptance criterion names. The cost of toggle is a microphone left open
    // by accident, which is why pushtotalk.js has a hard cap and why the
    // indicator names its target.
    //
    // `state()` exists for the same reason caffeine's does: so the route can be
    // driven and inspected without opening a dashboard.
    property var voicePtt: IpcHandler {
        target: "voice-ptt"
        function toggle(): string {
            if (LockState.sealed && !PushToTalkService.micOpen) return root.sealedAnswer
            if (!SettingsService.agentsEnabled) return root.agentsOff
            PushToTalkService.toggle()
            return PushToTalkService.indicatorLabel
        }
        function state(): string {
            if (LockState.sealed) return root.sealedAnswer
            return SettingsService.agentsEnabled ? PushToTalkService.phase : root.agentsOff
        }
    }

    // A paired phone as this computer's touchpad (rime-os contract §2.16).
    // The notch's Stop is a pointer target in a bar that never takes the
    // keyboard; this is the same Stop for a key binding or a script:
    // `qs ipc call touchpad stop`. `state()` is "" or the phone's name.
    property var touchpad: IpcHandler {
        target: "touchpad"
        function stop(): bool {
            const was = TouchpadService.live
            TouchpadService.stop()
            return was
        }
        function state(): string {
            if (LockState.sealed) return ""
            return TouchpadService.live ? TouchpadService.name : ""
        }
    }

    // The idle dim (services/IdleDimService.qml). hypridle decides when
    // the session is idle and calls these from src/config/hypridle.conf:
    // `qs ipc call idle dim | screenOff | wake`. The Shell restores the panel
    // itself when the person comes back, because hypridle can lose its own
    // on-resume. `state()` is "awake", "dimmed" or "off".
    property var idle: IpcHandler {
        target: "idle"
        function dim() { IdleDimService.dim() }
        function screenOff() { IdleDimService.screenOff() }
        function wake() { IdleDimService.wake() }
        function state(): string {
            return IdleDimService.idleState
        }
    }

    // Exposed independently so caffeine's actual inhibitor can be tested and
    // automated without opening the dashboard.
    property var caffeine: IpcHandler {
        target: "caffeine"
        function toggle(): bool {
            ShellState.caffeine = !ShellState.caffeine
            return ShellState.caffeine
        }
        function state(): bool {
            return ShellState.caffeine
        }
    }

    // The keyboard shortcut sheet (windows/CheatSheet.qml).
    property var cheatSheet: IpcHandler {
        target: "cheatsheet-toggle"
        function toggle() {
            if (LockState.sealed) return
            const next = !Popups.cheatSheetOpen
            Popups.closeAll()
            if (next) Popups.cheatSheetScreen = root.focusedScreenName()
            Popups.cheatSheetOpen = next
        }
    }

    // ── The shell itself, for the OS's live update engine ────
    // `sudo rime update` can replace the running Rime Shell. Before it does,
    // it asks `qs -p /usr/share/rime-shell ipc call shell state` whether every
    // session is unlocked (a replacement under the lock screen would drop the
    // lock); after starting the new shell it asks `... shell revision` as its
    // health check. Both are reads. There is deliberately no lock, no unlock
    // and nothing else here: the engine decides, this only answers.
    property var shellInfo: IpcHandler {
        target: "shell"

        function revision(): string {
            return root.shellRevision
        }

        function state(): string {
            const lock = root.shellLockState()
            const pid = Number(Quickshell.processId)
            return JSON.stringify({
                "revision":   root.shellRevision,
                "locked":     lock.locked,
                "lockSecure": lock.lockSecure,
                "pid":        Number.isInteger(pid) && pid > 0 ? pid : null
            })
        }
    }

    // The revision THIS process loaded, read once at startup and never again.
    // The engine replaces the shell's directory before it starts the new
    // shell, so a read at call time would have the old shell report the new
    // revision and the health check would prove nothing.
    property string shellRevision: ""
    property FileView _commitFile: FileView {
        path: Quickshell.shellDir + "/.rime-shell-commit"
        blockLoading: true
        printErrors: false
    }
    Component.onCompleted: {
        const t = String(root._commitFile.text() || "").trim()
        root.shellRevision = /^[0-9A-Za-z._-]{1,64}$/.test(t) ? t : ""
    }

    // Locked unless every flag says otherwise. `capturing` is a lock asked for
    // and not yet engaged (LockState waits up to 120 ms for its picture), and
    // `unlocking` is a correct password whose release has not landed: both are
    // still locked as far as replacing the shell is concerned. Anything that
    // cannot be read counts as locked.
    function shellLockState() {
        try {
            const secure = LockState.lockSecure === true
            const locked = LockState.locked !== false || LockState.unlocking !== false
                           || LockState.capturing !== false || secure
            return { "locked": locked, "lockSecure": secure }
        } catch (e) {
            return { "locked": true, "lockSecure": false }
        }
    }

    // ── Session Lock ─────────────────────────────────────────
    // External entry point for the native lock screen (windows/Lockscreen.qml).
    // Invoked by scripts/PowerControl.sh, hypridle's lock_cmd, and
    // `loginctl lock-session` → all via:
    //   qs ipc -c /usr/share/rime-shell call lockscreen lock
    //
    // SECURITY: unlock() is intentionally a no-op. Unlocking over IPC would be
    // a trivial lock bypass — the ONLY path back to unlocked is a successful
    // PAM authentication inside the lock surface.
    property var lockscreen: IpcHandler {
        target: "lockscreen"

        function lock() {
            LockState.lock()
        }

        function unlock() {
            // Deliberately does nothing. See note above.
        }
    }
}
