import Quickshell
import QtQuick
import QtQuick.Controls
import Quickshell.Io
import "../../"
import "../../components"
import "../../components/controls"
import "../"
import "../../nexus"

// Right column — brightness slider + scrollable quick-settings grid.

StatCard {
    id: root
    padding: 0
    focus: true

    // Set by DashHome: "these tiles are genuinely in front of a user". Gates the
    // nmcli/bluetoothctl/rfkill poll below.
    property bool onScreen: false

    // ── Compositor gating ─────────────────────────────────────────────────────
    // Three tiles here only work on some compositors, and every one of them now
    // asks CompositorService what the running one can do rather than what it is
    // called:
    //
    //   Night Light  can.nightLight    hyprsunset, Hyprland's CTM protocol
    //   Filter       can.screenShader  decoration:screen_shader
    //   Focus Mode   can.gaps          keeps the bar-shrink either way
    //
    // This card was the last consumer in the shell that spawned hyprctl itself
    // — two dialects of `hl.config`, a DPMS damage cycle and a `pgrep` — and
    // all of it is in HyprlandBackend.qml now. What is left here is the tile,
    // and the one genuinely compositor-neutral part: finding shader files on
    // the user's disk, which is a directory question and not an IPC one.

    // ─────────────────────────────────────────────────────────────────────────
    //  Brightness
    // ─────────────────────────────────────────────────────────────────────────
    // Backed by BrightnessService: one shared, inotify-driven source instead of
    // this card's own `brightnessctl -m` once a second for the whole session.
    readonly property real _brightVal: BrightnessService.value

    function _setBright(v) {
        BrightnessService.set(v)
    }

    // ─────────────────────────────────────────────────────────────────────────
    //  Wi-Fi
    // ─────────────────────────────────────────────────────────────────────────
    property bool   wifiOn:   false
    property string wifiSSID: ""

    Process { id: wifiRadioRead; command: ["bash", "-c", "nmcli radio wifi"]; running: false
        stdout: SplitParser { onRead: function(l) {
            root.wifiOn = l.trim() === "enabled"
            // Expose to ShellState — suppressed while hotspot owns the interface
            ShellState.wifiOn = root.wifiOn && !ShellState.hotspot
        } } }
    Process { id: wifiSSIDRead
        command: ["bash", "-c",
            "nmcli -t -f ACTIVE,SSID dev wifi 2>/dev/null | grep '^yes:' | head -1 | cut -d: -f2"]
        running: false
        stdout: SplitParser { onRead: function(l) { root.wifiSSID = l.trim() } } }
    Process { id: wifiToggleProc; command: []; running: false
        onRunningChanged: if (!running) _wifiPoll() }
    function _wifiPoll() {
        wifiRadioRead.running = false; wifiRadioRead.running = true
        wifiSSIDRead.running  = false; wifiSSIDRead.running  = true
    }
    function _wifiToggle() {
        // Do not allow wifi toggle while hotspot is using the interface
        if (root.hotspotOn || root.hotspotBusy) return
        root.wifiOn = !root.wifiOn           // optimistic — tile updates now
        ShellState.wifiOn = root.wifiOn
        wifiToggleProc.command = ["bash", "-c",
            "nmcli radio wifi " + (root.wifiOn ? "on" : "off")]
        wifiToggleProc.running = false
        wifiToggleProc.running = true
    }

    // ─────────────────────────────────────────────────────────────────────────
    //  Bluetooth
    // ─────────────────────────────────────────────────────────────────────────
    property bool   btOn:     false
    property string btDevice: ""

    Process { id: btPowerRead
        command: ["bash", "-c",
            "bluetoothctl show 2>/dev/null | grep '^\\s*Powered:' | awk '{print $2}'"]
        running: false
        stdout: SplitParser { onRead: function(l) { root.btOn = l.trim() === "yes" } } }
    Process { id: btDeviceRead
        command: ["bash", "-c",
            "bluetoothctl devices Connected 2>/dev/null | head -1 | cut -d' ' -f3-"]
        running: false
        stdout: SplitParser { onRead: function(l) { root.btDevice = l.trim() } } }
    Process { id: btToggleProc; command: []; running: false
        onRunningChanged: if (!running) {
            _btPoll()
        }
    }        
    function _btPoll() {
        btPowerRead.running  = false; btPowerRead.running  = true
        btDeviceRead.running = false; btDeviceRead.running = true
    }
    function _btToggle() {
        var turningOn = !root.btOn
        root.btOn = turningOn                // optimistic

        btToggleProc.command = ["bash", "-c",
            "bluetoothctl power " + (turningOn ? "on" : "off")]
        btToggleProc.running = false
        btToggleProc.running = true
    }

    // ─────────────────────────────────────────────────────────────────────────
    //  Night Light
    // ─────────────────────────────────────────────────────────────────────────
    // The tool, the process that adopts an already-running one, the kill and the
    // temperature all live in CompositorService, once, for every compositor.
    // This tile owns no processes at all.
    readonly property bool nightLightOn: CompositorService.nightLightActive

    // What the tile says under its label. In order: the failure the mechanism
    // reported, the temperature while it is on, and — when the compositor has
    // no mechanism at all — the reason, rather than nothing.
    readonly property string nightLightSub: {
        if (CompositorService.nightLightError !== "") return "Failed"
        if (!CompositorService.nightLightSupported) return "Unsupported here"
        if (root.nightLightOn) return CompositorService.nightLightTemperature + "K"
        return ""
    }

    function _nightLightToggle() {
        CompositorService.setNightLight(!root.nightLightOn)
    }

    // ─────────────────────────────────────────────────────────────────────────
    //  Caffeine
    //
    //  A plain bool. The mechanisms hang off it elsewhere — a logind `idle`
    //  block inhibitor in ShellState (the one that works everywhere) and a
    //  Wayland surface inhibitor per TopBar window — and BOTH are held on every
    //  compositor, so this tile is never conditional on the session. Unlike
    //  Night Light and Filter above, it therefore has no capability gate and no
    //  `visible:`: a tile that can disappear is how a feature quietly stops
    //  existing on the compositor nobody tested.
    // ─────────────────────────────────────────────────────────────────────────
    readonly property bool caffeineOn: ShellState.caffeine

    function _caffeineToggle() {
        ShellState.caffeine = !ShellState.caffeine
    }

    // ─────────────────────────────────────────────────────────────────────────
    //  Lid stays awake  (roadmap P1-063)
    //
    //  NOT the same thing as Caffeine, and the two are next to each other on
    //  purpose so the difference is visible. Caffeine takes an `idle` block
    //  inhibitor: it stops the screen dimming, blanking and locking, and it
    //  does NOTHING about the lid — logind acts on a lid switch whether or not
    //  idle is inhibited. This tile is the pin behind a `handle-lid-switch`
    //  inhibitor, which is the only thing that stops a close suspending the
    //  machine.
    //
    //  ── What a tap does, and what it deliberately cannot do ────────────────
    //
    //  on <-> auto, and never `off`. `off` means "suspend on a close whatever
    //  is running", which kills an agent mid-build; it is a deliberate choice
    //  with a real consequence and it belongs next to the sentence that
    //  explains it, on Config -> Closing the Lid, not under a fingertip on a
    //  two-state tile. lid.js's `tileToggle` is what enforces that, and
    //  tests/lid-test.js asserts no input to it can return `off`.
    //
    //  The tile is lit by the PIN, not by the decision. One lit because an
    //  agent happens to be running would go dark when the agent finished, and
    //  its owner would read that as their setting having been forgotten.
    //
    //  ── It says when it is not the thing deciding ──────────────────────────
    //
    //  logind consults `HandleLidSwitchDocked` (default `ignore`) BEFORE any
    //  inhibitor, so a machine with an external display already ignores its lid
    //  and Rime is not why. The sublabel says so, because the tile is where
    //  somebody looks before they trust it. A guard that is about to suspend
    //  the machine outranks even that — it is Rime calling `systemctl suspend`
    //  itself, so it happens docked or not.
    //
    //  No privilege anywhere: `rime lid pin` writes the owner's own
    //  ~/.config/rime/lid.toml and the inhibitor is `allow_active=yes` for an
    //  ordinary session. A polkit prompt from this tile would be a defect.
    // ─────────────────────────────────────────────────────────────────────────
    readonly property var lidTile: LidService.tile

    function _lidToggle() {
        LidService.toggle()
    }

    // The service polls two short-lived `rime` processes per sweep, so it runs
    // while this card is genuinely in front of somebody and not otherwise.
    ServiceRef {
        service: LidService
        active:  root.onScreen
    }

    // ─────────────────────────────────────────────────────────────────────────
    //  Do Not Disturb
    // ─────────────────────────────────────────────────────────────────────────
    function _dndToggle() {
        ShellState.dnd = !ShellState.dnd
    }

    // ─────────────────────────────────────────────────────────────────────────
    //  Hotspot — direct toggle; requires ethernet connection
    // ─────────────────────────────────────────────────────────────────────────
    property bool   hotspotOn:     false
    property bool   hotspotBusy:   false
    property bool   _hsWifiWasOff: false  // wifi radio was off when hotspot started; restore on stop
    property string hotspotLabel:  ""    // sublabel: "Active" | "Not on ethernet" | ""
    property string _hsSSID:       "RimeShell"
    // The connection profile the hotspot was saved under before the rename. It
    // is a NetworkManager profile, stored outside this shell, and one left
    // behind (a hotspot that was on when the machine went down) would sit next
    // to the new one for good. Every place that deletes the current profile
    // deletes this one too; the "is a hotspot up" poll already matches both.
    readonly property string _hsOldConDelete: "nmcli con delete ApexShellHotspot 2>/dev/null; "  // rime-rename: keep (NM profile name the APEX shell created)
    property string _hsPassword:   "changeme1"
    // Empty until hsIfaceProc resolves the real device. It used to default to
    // "wlan0", so the first hotspot toggle on a wlp*-named card (or on a machine
    // with no wireless at all) ran nmcli against a device that does not exist.
    property string _hsWifiIface:  ""

    readonly property string _hsCfgPath:
        Quickshell.env("HOME") + "/.config/rime-shell/src/user_data/hotspot.json"

    // Load config on startup
    Process {
        id: hsCfgLoadProc
        command: ["bash", "-c",
            "[ -f '" + root._hsCfgPath + "' ] || " +
            "(mkdir -p \"$(dirname '" + root._hsCfgPath + "')\" && " +
            "printf '%s' '{\"ssid\":\"RimeShell\",\"password\":\"changeme1\"}' > '" + root._hsCfgPath + "'); " +
            "cat '" + root._hsCfgPath + "'"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: { root._hsParse(text); hsCfgFile.reload() }
        }
    }

    // Kept current, not read once (UI/UX Phase 19): the Hotspot pane saves the
    // name and password to this file, and the tile read it only at startup — a
    // changed password did not reach the hotspot until the Home page was rebuilt
    // (HotspotTab's header claimed a re-read "on next hotspot start" that never
    // happened). The process above only creates the file on first run.
    FileView {
        id: hsCfgFile
        path: root._hsCfgPath
        watchChanges: true
        printErrors: false
        onFileChanged: hsCfgFile.reload()
        onLoaded: root._hsParse(hsCfgFile.text())
    }
    function _hsParse(t) {
        try {
            var o = JSON.parse(t.trim())
            if (o.ssid)     root._hsSSID     = o.ssid
            if (o.password) root._hsPassword = o.password
        } catch (e) {}
    }

    // Detect WiFi interface name
    Process {
        id: hsIfaceProc
        command: ["bash", "-c",
            "nmcli -g DEVICE,TYPE dev 2>/dev/null | awk -F: '$2==\"wifi\"{print $1; exit}'"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                var n = text.trim()
                if (n !== "") root._hsWifiIface = n
            }
        }
    }

    // Check if ethernet is connected
    Process {
        id: hsEthernetCheck
        command: ["bash", "-c",
            "nmcli -t -f TYPE,STATE dev 2>/dev/null | grep -c 'ethernet:connected'"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                var hasEth = parseInt(text.trim()) > 0
                if (!hasEth) {
                    root.hotspotLabel = "Not on ethernet"
                    root.hotspotBusy  = false
                    return
                }
                // Remember whether wifi radio was off so we can restore it on stop
                root._hsWifiWasOff = !root.wifiOn
                // Ethernet confirmed — start hotspot
                root._hsDoStart()
            }
        }
    }

    // Check hotspot status
    Process {
        id: hotspotCheck
        command: ["bash", "-c",
            "nmcli -t -f TYPE,STATE dev 2>/dev/null | grep -c 'wifi:connected'"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                // If WiFi device shows 'connected' in AP mode that's our hotspot
                // Cross-check with ap-like connection
                hsActiveCheckProc.running = false; hsActiveCheckProc.running = true
            }
        }
    }

    Process {
        id: hsActiveCheckProc
        command: ["bash", "-c",
            "nmcli -t -f NAME,STATE,DEVICE con show --active 2>/dev/null" +
            " | awk -F: '$1~/[Hh]otspot/{found=1} END{print found+0}'"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                root.hotspotOn     = parseInt(text.trim()) > 0
                ShellState.hotspot = root.hotspotOn
                root.hotspotLabel  = root.hotspotOn ? "Active" : ""
                // WiFi interface is owned by hotspot — suppress from ShellState
                if (root.hotspotOn) ShellState.wifiOn = false
            }
        }
    }

    // Start hotspot
    Process {
        id: hsStartProc
        command: []
        running: false
        stderr: StdioCollector { id: hsStartErr }
        onRunningChanged: if (!running) {
            root.hotspotBusy = false
            // Re-check actual state after nmcli exits
            hsActiveCheckProc.running = false; hsActiveCheckProc.running = true
        }
        onExited: function(code, status) {
            if (code === 0) {
                root.hotspotOn     = true
                root.hotspotLabel  = "Active"
                ShellState.hotspot = true
                // WiFi interface now owned by hotspot
                ShellState.wifiOn  = false
            } else {
                root.hotspotOn    = false
                // exit 2 = no wireless interface on this machine at all.
                root.hotspotLabel = (code === 2) ? "No Wi-Fi device" : "Failed"
                ShellState.hotspot = false
                hsLabelResetTimer.restart()
            }
        }
    }

    // Stop hotspot
    Process {
        id: hsStopProc
        // Disconnect by interface — works regardless of what nmcli named the connection
        command: ["bash", "-c",
            "nmcli device disconnect " + root._hsWifiIface + " 2>/dev/null; " +
            "nmcli con delete RimeShellHotspot 2>/dev/null; " + root._hsOldConDelete + "true"]
        running: false
        onRunningChanged: if (!running) {
            root.hotspotBusy   = false
            root.hotspotOn     = false
            ShellState.hotspot = false
            if (root._hsWifiWasOff) {
                // Wifi radio was off before hotspot started — restore that state.
                // Turn the radio back off so the interface cycle is clean.
                root.wifiOn       = false
                ShellState.wifiOn = false
                wifiToggleProc.command = ["bash", "-c", "nmcli radio wifi off"]
                wifiToggleProc.running = false
                wifiToggleProc.running = true
                root._hsWifiWasOff = false
            } else {
                // Radio was already on — just re-expose wifi state and re-poll for SSID
                ShellState.wifiOn = root.wifiOn
                _wifiPoll()
            }
        }
    }

    Timer { id: hsLabelResetTimer; interval: 3000; repeat: false
        onTriggered: { if (root.hotspotLabel === "Failed") root.hotspotLabel = "" } }

    // Ethernet disconnect watcher — runs during polling when hotspot is active
    Process {
        id: hsEthernetLiveCheck
        command: ["bash", "-c",
            "nmcli -t -f TYPE,STATE dev 2>/dev/null | grep -c 'ethernet:connected'"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.hotspotOn || root.hotspotBusy) return
                var hasEth = parseInt(text.trim()) > 0
                if (!hasEth) {
                    // Ethernet lost — tear down hotspot automatically
                    root.hotspotLabel = "Ethernet lost"
                    root.hotspotBusy  = true
                    // Rebuild stop command with current iface before running
                    hsStopProc.command = ["bash", "-c",
                        "nmcli device disconnect " + root._hsWifiIface + " 2>/dev/null; " +
                        "nmcli con delete RimeShellHotspot 2>/dev/null; " + root._hsOldConDelete + "true"]
                    hsStopProc.running = false; hsStopProc.running = true
                    hsLabelResetTimer.restart()
                }
            }
        }
    }

    function _hsDoStart() {
        // SSID / password / interface go in as positional args so they are never
        // spliced into the script. The interface is re-resolved here if startup
        // detection has not landed yet, and a machine with no wireless device at
        // all now fails fast with "No Wi-Fi" instead of running nmcli against a
        // nonexistent "wlan0".
        hsStartProc.command = ["bash", "-c",
            "IFACE=\"$3\"; " +
            "[ -n \"$IFACE\" ] || IFACE=$(nmcli -g DEVICE,TYPE dev 2>/dev/null " +
            "| awk -F: '$2==\"wifi\"{print $1; exit}'); " +
            "[ -n \"$IFACE\" ] || exit 2; " +
            // Silently bring the wifi radio up if it was off (ethernet-only scenario).
            // nmcli needs the radio enabled before it can create an AP connection.
            "nmcli radio wifi on 2>/dev/null; " +
            "sleep 1; " +
            // Disconnect whatever is currently on the interface
            "nmcli device disconnect \"$IFACE\" 2>/dev/null; " +
            "nmcli con delete RimeShellHotspot 2>/dev/null; " + root._hsOldConDelete +
            "nmcli device wifi hotspot " +
                "ifname \"$IFACE\" ssid \"$1\" password \"$2\" " +
                "con-name RimeShellHotspot 2>&1",
            "--", root._hsSSID, root._hsPassword, root._hsWifiIface]
        hsStartProc.running = false; hsStartProc.running = true
    }

    function _hotspotToggle() {
        if (root.hotspotBusy) return
        if (root.hotspotOn) {
            root.hotspotBusy  = true
            root.hotspotLabel = ""
            // Rebuild with current iface (detected after startup)
            hsStopProc.command = ["bash", "-c",
                "nmcli device disconnect \"" + root._hsWifiIface + "\" 2>/dev/null; " +
                "nmcli con delete RimeShellHotspot 2>/dev/null; " + root._hsOldConDelete + "true"]
            hsStopProc.running = false; hsStopProc.running = true
        } else {
            root.hotspotBusy  = true
            root.hotspotLabel = ""
            // Check ethernet first, then start
            hsEthernetCheck.running = false; hsEthernetCheck.running = true
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    //  Airplane Mode  (rfkill)
    // ─────────────────────────────────────────────────────────────────────────
    property bool airplaneOn: false

    Process { id: airplaneCheck
        command: ["bash", "-c",
            // Airplane = ALL radios soft-blocked.
            // nmcli radio wifi off blocks only wifi via rfkill — not bluetooth/wwan.
            // So count devices that are NOT blocked; if zero, airplane mode is on.
            "notBlocked=$(rfkill list all 2>/dev/null | grep -c 'Soft blocked: no');" +
            " total=$(rfkill list all 2>/dev/null | grep -c 'Soft blocked:');" +
            " [ \"$total\" -gt 0 ] && [ \"$notBlocked\" -eq 0 ] && echo yes || echo no"]
        running: false
        stdout: SplitParser {
            onRead: function(l) { root.airplaneOn = l.trim() === "yes" }
        }
    }
    Process { id: airplaneOn_proc
        command: ["bash", "-c", "rfkill block all"]; running: false
        onRunningChanged: if (!running) root.airplaneOn = true }
    Process { id: airplaneOff_proc
        command: ["bash", "-c", "rfkill unblock all"]; running: false
        onRunningChanged: if (!running) root.airplaneOn = false }
    function _airplaneToggle() {
        if (root.airplaneOn) {
            airplaneOff_proc.running = false; airplaneOff_proc.running = true
        } else {
            airplaneOn_proc.running = false; airplaneOn_proc.running = true
        }
    }

    // Focus Mode: state/FocusMode.qml (a singleton, so SUPER+B works before
    // this page has ever been built).

    // ─────────────────────────────────────────────────────────────────────────
    //  Filter  (screen shader)
    //
    //  Tile click: runs bash `find`, opens picker popup above the tile.
    //  Picker has "Off" at top + all available shaders.
    //  Selecting a shader hands its ABSOLUTE PATH to the adapter; selecting the
    //  active one or "Off" hands it "".
    //
    //  What used to be here: two dialects of `hyprctl`, a DPMS damage cycle and
    //  a `python3 -c` JSON reader. All of that is HyprlandBackend's now. The
    //  split is deliberate — *which file* is a question about the user's shader
    //  directories, and *how to apply it* is a question about the compositor.
    // ─────────────────────────────────────────────────────────────────────────
    readonly property string currentFilter: CompositorService.screenShader
    property var    filterList:       []
    property bool   filterPickerOpen: false

    // name → absolute path, built from the same `find` that fills filterList.
    //
    // The old code re-ran `find` at apply time with the chosen name spliced
    // into a `-name` pattern, which meant the shader name reached a shell as
    // code. Resolving once at list time and passing the path as an argument
    // removes that entirely, and it removes the silent failure mode where the
    // second `find` came back empty and the apply did nothing.
    property var _filterPaths: ({})

    // Add your standard shader directories here (space-separated)
    // Shell-owned shaders are resolved from Quickshell.shellDir so they are found
    // wherever the shell is checked out, not only at ~/.local/src/rime-shell.
    property string shaderPaths: "~/.config/hypr/shaders ~/.local/share/hypr/shaders /usr/share/hyprshade/shaders "
                                 + "'" + Quickshell.shellDir + "/src/config/shaders'"

    function _filterApply(name) {
        // No compositor guard needed: setScreenShader refuses on a backend
        // without the capability and spawns nothing. This function used to have
        // no guard at all and fired hyprctl on niri and on any third compositor.
        var turningOff = (name === "" || name === root.currentFilter)
        if (turningOff) {
            CompositorService.setScreenShader("")
        } else {
            var path = root._filterPaths[name]
            // An entry with no resolved path cannot be applied. Nothing is
            // handed to the adapter, because "" means OFF and turning the
            // filter off is not what the user asked for.
            if (path === undefined || path === "") { root.filterPickerOpen = false; return }
            CompositorService.setScreenShader(path)
        }
        root.filterPickerOpen = false
    }

    Connections {
        target: WallpaperService
        // A wallpaper apply can reload the compositor's config, which resets
        // the shader to whatever the config file says. Re-read rather than keep
        // showing the value from before the reload.
        enabled: CompositorService.can.screenShader
        function onWallpaperApplied(path) {
            CompositorService.refreshScreenShader()
        }
    }

    Connections {
        target: Popups
        function onDashboardOpenChanged() {
            if (!Popups.dashboardOpen) root.filterPickerOpen = false
        }
    }

    Process {
        id: filterListProc
        // Replaces `hyprshade ls` by searching your directories. Full paths
        // now, not basenames: the picker needs a label AND something to apply.
        command: ["bash", "-c", "find " + root.shaderPaths + " -maxdepth 1 -type f \\( -name '*.glsl' -o -name '*.frag' \\) 2>/dev/null | sort"]
        running: false
        stdout: SplitParser {
            onRead: function(l) {
                var p = l.trim()
                if (p === "") return
                var n = p.replace(/^.*\//, "").replace(/\.[^.]*$/, "")
                if (n === "") return
                // First path wins, which is what the old `sort -u | head -n 1`
                // pair did: a shader in ~/.config shadows one in /usr/share.
                if (root._filterPaths[n] !== undefined) return
                var m = root._filterPaths
                m[n] = p
                root._filterPaths = m
                root.filterList = root.filterList.concat([n])
            }
        }
    }

    function _filterOpen() {
        root.filterList  = []
        root._filterPaths = ({})
        filterListProc.running = false
        filterListProc.running = true
        root.filterPickerOpen  = true
    }

    // ─────────────────────────────────────────────────────────────────────────
    //  Polling timer
    // ─────────────────────────────────────────────────────────────────────────
    // Roughly six forks every five seconds (two nmcli for wifi, two
    // bluetoothctl, a hotspot check and an rfkill check). None of it is
    // meaningful unless a human is looking at the tiles, so it runs only while
    // the card is actually on screen. It fires immediately on becoming visible,
    // so the tiles are never stale when the dashboard opens.
    Timer {
        interval: 5000; running: root.onScreen; repeat: true; triggeredOnStart: true
        onTriggered: {
            _wifiPoll(); _btPoll()
            hsActiveCheckProc.running = false; hsActiveCheckProc.running = true
            airplaneCheck.running = false; airplaneCheck.running = true
            // Monitor ethernet while hotspot is active
            if (root.hotspotOn && !root.hotspotBusy) {
                hsEthernetLiveCheck.running = false; hsEthernetLiveCheck.running = true
            }
        }
    }

    Component.onCompleted: {
        // Night-light and screen-shader state are no longer probed here: the
        // backend owns both and reads them once at startup, so the tiles are
        // correct the first time the dashboard opens instead of a fork later.
        _wifiPoll(); _btPoll()
        hotspotCheck.running    = true
        airplaneCheck.running   = true
        hsCfgLoadProc.running   = true
        hsIfaceProc.running     = true
        hsActiveCheckProc.running = true
    }

    // ── The quick-settings-tile extension point (roadmap §16) ─────────────────
    // Non-visual: it hosts one Loader per granted tile plugin and exposes the
    // sanitised descriptors the Repeater at the end of the grid draws. A plugin
    // tile cannot flip a system switch — that would be the `system` permission,
    // which is refused at load — so it surfaces information and acts inside
    // whatever it was granted. See PluginTiles.qml.
    PluginTiles { id: pluginTiles }

    // ── Declutter shell ──────────────────────────────────────────────────────
    // Eight tiles: Wi-Fi, Bluetooth, Airplane Mode, Night Light, Caffeine,
    // Focus Mode, Do Not Disturb and Screen Recording. Hotspot, Filter, the lid,
    // the notepad and the plugins' tiles are in a second grid behind a More
    // row that opens in place. Each of those is one component used twice: in
    // the first grid, hidden under the setting, and in the second, which only
    // exists under it. A tile holds no state of its own (it binds to this
    // card and to services), so the two are the same tile, and the first grid
    // with the setting off is the grid as it was.
    readonly property bool declutter: SettingsService.declutterShell   // declutter-route: quick-tiles
    property bool moreOpen: false
    onDeclutterChanged: root.moreOpen = false

    // Where a tile's own settings are, for its chevron, a right-click or a
    // long press under Declutter shell. The Dashboard closes on the way.
    function openTileHome(target) {
        const at = target.indexOf(":")
        const kind = target.slice(0, at), arg = target.slice(at + 1)
        const screen = Popups.dashboardScreen
        Popups.closeAll()
        if (kind === "network") {
            Popups.networkPage = arg
            Popups.networkOpen = true
        } else if (kind === "nexus") {
            NexusState.openAt(arg, screen)
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    //  UI
    // ─────────────────────────────────────────────────────────────────────────
    Column {
        anchors { fill: parent; margins: 12 }
        spacing: 0

        // ── Brightness ────────────────────────────────────────────────────────
        Item {
            width: parent.width
            height: 52

            SectionLabel {
                id: brightLbl
                anchors { left: parent.left; top: parent.top }
                text: "Brightness"
            }
            Text {
                anchors { right: parent.right; top: parent.top }
                text: Math.round(root._brightVal * 100) + "%"
                // A value: the readout treatment (UI/UX Phase 17).
                font.pixelSize: theme.typeMono; font.family: Theme.fontMono
                color: Theme.textSecondary
            }

            Row {
                anchors { left: parent.left; right: parent.right; top: brightLbl.bottom; topMargin: 8 }
                spacing: 8

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "󰃞"; font.pixelSize: theme.fs(13)
                    color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.35)
                }

                Item {
                    id: btw
                    width: parent.width - 13 - 13 - parent.spacing * 2
                    height: 30; anchors.verticalCenter: parent.verticalCenter
                    anchors.bottomMargin: 30
                    readonly property int thumbD: 14

                    // On the keyboard, as the audio sliders (ChannelColumn): a
                    // Tab stop; Up/Right and Down/Left step 5 %, Page Up/Down
                    // 20 %, Home and End the ends (the service floors a zero).
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Slider
                    Accessible.name: "Brightness"
                    Accessible.description: Math.round(root._brightVal * 100) + "%"
                    function _nudge(d) { root._setBright(Math.max(0, Math.min(1, root._brightVal + d))) }
                    Keys.onPressed: function (event) {
                        if      (event.key === Qt.Key_Up   || event.key === Qt.Key_Right) btw._nudge(0.05)
                        else if (event.key === Qt.Key_Down || event.key === Qt.Key_Left)  btw._nudge(-0.05)
                        else if (event.key === Qt.Key_PageUp)   btw._nudge(0.2)
                        else if (event.key === Qt.Key_PageDown) btw._nudge(-0.2)
                        else if (event.key === Qt.Key_Home)     root._setBright(0)
                        else if (event.key === Qt.Key_End)      root._setBright(1)
                        else return
                        event.accepted = true
                    }
                    Rectangle {
                        anchors.fill: btrack; anchors.margins: -5
                        radius: height / 2
                        color: "transparent"; border.width: 2; border.color: Theme.accentText
                        visible: btw.activeFocus
                    }

                    Rectangle {
                        id: btrack
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width; height: 5; radius: height / 2
                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
                        Rectangle {
                            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                            width: bfillW.value
                            // Glides only for a change made elsewhere (a brightness
                            // key) while the Dashboard is on screen; hidden or under
                            // the pointer it snaps, so it neither opens on an old
                            // level nor trails the finger (the "jitter";
                            // ChannelColumn, the same).
                            SpringFollower { id: bfillW; role: "valueFollow"
                                             live: !bdrag.pressed
                                                   && btrack.visible && (btrack.Window.window ? btrack.Window.window.visible : false)
                                             target: Math.max(btrack.radius * 2, btrack.width * root._brightVal) }
                            radius: parent.radius; color: Theme.active
                        }
                        // Drag or click to set brightness. No wheel handler: a
                        // value bar in this shell never reads the wheel.
                        MouseArea {
                            id: bdrag
                            // A 5 px bar with a 32 px target (hitMin): its row
                            // holds nothing else to press; x still maps 1:1.
                            anchors.fill: parent; anchors.topMargin: -13.5; anchors.bottomMargin: -13.5
                            cursorShape: Qt.PointingHandCursor
                            function _c(mx) {
                                return Math.max(0.0, Math.min(1.0,
                                    (mx - btw.thumbD/2) / (btrack.width - btw.thumbD)))
                            }
                            onPressed:         root._setBright(_c(mouseX))
                            onPositionChanged: if (pressed) root._setBright(_c(mouseX))
                        }
                    }

                    Rectangle {
                        width: btw.thumbD; height: btw.thumbD; radius: btw.thumbD / 2
                        color: Theme.fixedLight; anchors.verticalCenter: parent.verticalCenter
                        x: bthumbX.value
                        SpringFollower { id: bthumbX; role: "valueFollow"
                                         live: !bdrag.pressed
                                               && btrack.visible && (btrack.Window.window ? btrack.Window.window.visible : false)
                                         target: Math.max(0, Math.min(btw.width - btw.thumbD, root._brightVal * (btw.width - btw.thumbD))) }
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "󰃠"; font.pixelSize: theme.fs(13)
                    color: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.75)
                }
            }
        }

        Rectangle {
            width: parent.width; height: 1
            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
        }
        Item { width: parent.width; height: 8 }

        SectionLabel {
            id: qsLbl; width: parent.width
            text: "Quick settings"
        }
        Item { width: parent.width; height: 8 }

        // ── Tile grid ─────────────────────────────────────────────────────────
        Item {
            id: gridBox
            width:  parent.width
            height: root.height - 12 - 52 - 1 - 8 - qsLbl.height - 8

            // Whole rows only. The grid scrolls when there are more tiles than
            // room, and the window onto it used to stop wherever the card did,
            // so at 1920x1080 the last row it showed was cut through its
            // labels. The window is now a whole number of rows tall, at rest
            // at either end of the scroll; the bar at its right edge says
            // there is more.
            readonly property real rowStep: tileGrid.btnH + tileGrid.spacing
            readonly property int  rowsTotal: {
                let n = 0
                for (const c of tileGrid.visibleChildren)
                    if (c.width > 0 && c.height > 0) n++      // a Repeater is a child too
                return Math.ceil(n / tileGrid.columns)
            }
            readonly property int  rowsFit: Math.max(1, Math.floor((gridBox.height + tileGrid.spacing) / gridBox.rowStep))
            readonly property bool scrolls: gridBox.rowsTotal > gridBox.rowsFit

            Flickable {
                id: flick
                // 4 px past the column on every side, and the grid inset by the
                // same 4: the tiles sit where they did, and the clip leaves room
                // for a focus ring (RimeFocusRing draws 4 px outside its tile).
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: -4 }
                height: gridBox.scrolls ? gridBox.rowsFit * gridBox.rowStep - tileGrid.spacing + 8
                                        : gridBox.height + 8
                contentWidth:   width
                contentHeight:  tileGrid.implicitHeight + 8
                                + (moreLoader.item ? tileGrid.spacing + moreLoader.item.implicitHeight : 0)
                clip:           true
                boundsBehavior: Flickable.StopAtBounds

                // Tab onto a tile below the fold scrolls it into view.
                function keepInView(item) {
                    const y = item.mapToItem(flick.contentItem, 0, 0).y
                    if (y - 4 < flick.contentY)
                        flick.contentY = Math.max(0, y - 4)
                    else if (y + item.height + 4 > flick.contentY + flick.height)
                        flick.contentY = Math.min(flick.contentHeight - flick.height,
                                                  y + item.height + 4 - flick.height)
                }

                // The four tiles the More grid holds under Declutter shell,
                // one definition for both grids.
                component HotspotTile: TglBtn {
                    homeTarget: "network:hotspot"
                    on: root.hotspotOn || root.hotspotBusy
                    icon: "󰀃"
                    label: "Hotspot"
                    sublabel: root.hotspotLabel
                    onToggled: root._hotspotToggle()
                }
                component FilterTile: TglBtn {
                    on:       root.currentFilter !== ""
                    icon:     "󱡓"
                    label:    "Filter"
                    sublabel: root.currentFilter !== "" ? root.currentFilter : ""
                    onToggled: root._filterOpen()
                }
                component LidTile: TglBtn {
                    homeTarget: "nexus:lid"
                    on:       root.lidTile.on
                    icon:     root.lidTile.icon
                    label:    root.lidTile.label
                    sublabel: root.lidTile.sublabel
                    onToggled: root._lidToggle()
                }
                component NotepadTile: TglBtn {
                    on:    NotepadState.open
                    icon:  "󰎞"
                    label: "Notepad"
                    onToggled: {
                        if (NotepadState.open) { NotepadState.close(); return }
                        const screen = Popups.dashboardScreen !== "" ? Popups.dashboardScreen : IpcManager.focusedScreenName()
                        Popups.closeAll()
                        NotepadState.openAt(screen)
                    }
                }

                component TglBtn: RimePressable {
                    id: btn
                    required property bool   on
                    required property string icon
                    required property string label
                    property  string sublabel: ""
                    // Where this tile's own settings are ("network:<tab>" or
                    // "nexus:<page>"): under Declutter shell a chevron, a
                    // right-click and a long press go there.
                    property  string homeTarget: ""
                    property  bool   _held: false
                    signal toggled()

                    // The tile (UI/UX Phase 17): one surface and one label say
                    // on or off. It said it four ways — the fill, a status dot,
                    // the icon's colour and the label's weight — and drew a
                    // border round each of ten tiles inside a bordered card. Off
                    // is the card's second surface level, on is the accent
                    // container; the sublabel line is always reserved, so every
                    // label in a row sits on one baseline.
                    radius: theme.radiusM
                    Accessible.checkable: true
                    Accessible.checked: btn.on
                    Accessible.name: btn.label + (btn.sublabel !== "" ? ", " + btn.sublabel : "")
                    // A long press went to the tile's settings: its release
                    // is not also a toggle.
                    onActivated: { if (btn._held) { btn._held = false; return } btn.toggled() }
                    onActiveFocusChanged: if (btn.activeFocus) flick.keepInView(btn)

                    Rectangle {
                        anchors.fill: parent; radius: parent.radius
                        color: btn.tint(btn.on ? Theme.accentContainer : Theme.surfaceOverlay)
                        Behavior on color { MotionColor { role: "state" } }
                    }

                    Text {
                        anchors { top: parent.top; left: parent.left; margins: theme.px(9) }
                        text: btn.icon; font.pixelSize: theme.fs(17)
                        color: btn.on ? Theme.textOnAccentContainer : Theme.iconDefault
                        Behavior on color { MotionColor { role: "state" } }
                    }
                    Column {
                        id: tileText
                        // A two-line sublabel sits the block 2 px lower and
                        // drops the gap, so the label stays clear of the icon.
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom
                                  margins: theme.px(8); bottomMargin: subText.long ? theme.px(6) : theme.px(8) }
                        spacing: subText.long ? 0 : theme.px(1)
                        // The caption size, shrinking to fit a narrow tile rather than
                        // eliding "Do Not Disturb" to "Do Not Dist…" — never under 9.
                        Text {
                            width: parent.width
                            text: btn.label
                            font.pixelSize: theme.typeCaption; font.weight: Font.Medium
                            fontSizeMode: Text.HorizontalFit; minimumPixelSize: theme.fs(9)
                            color: btn.on ? Theme.textOnAccentContainer : Theme.textSecondary
                            elide: Text.ElideRight
                            Behavior on color { MotionColor { role: "state" } }
                        }
                        // One line in the mono caption while it fits. A longer
                        // one ("lid behaviour unknown", "docked — logind
                        // ignores the lid") takes two lines in the narrower UI
                        // face instead of losing its end; the column grows
                        // upward into the room under the icon.
                        Item {
                            width: parent.width
                            height: Math.max(theme.px(13), subText.implicitHeight)
                            TextMetrics {
                                id: subOneLine
                                font.pixelSize: theme.typeCaption; font.family: Theme.fontMono
                                text: btn.sublabel
                            }
                            Text {
                                id: subText
                                readonly property bool long: subOneLine.advanceWidth > parent.width
                                width: parent.width
                                text: btn.sublabel
                                font.pixelSize: long ? theme.fs(9) : theme.typeCaption
                                font.family: long ? Theme.fontUi : Theme.fontMono
                                lineHeight: long ? 0.85 : 1
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                color: btn.on ? Theme.textOnAccentContainer : Theme.textTertiary
                                opacity: btn.on ? 0.8 : 1
                                elide: Text.ElideRight
                            }
                        }
                    }
                    RimeFocusRing { target: btn }

                    Loader {
                        anchors.fill: parent
                        active: root.declutter && btn.homeTarget !== ""   // declutter-route: quick-tiles
                        sourceComponent: Item {
                            // A press starts clean: a long press whose release
                            // never arrived (the Dashboard closed under it)
                            // must not eat the next click.
                            Connections {
                                target: btn
                                function onPressedChanged() { if (btn.pressed) btn._held = false }
                            }
                            TapHandler {
                                acceptedButtons: Qt.RightButton
                                onTapped: root.openTileHome(btn.homeTarget)
                            }
                            TapHandler {
                                acceptedButtons: Qt.LeftButton
                                onLongPressed: { btn._held = true; root.openTileHome(btn.homeTarget) }
                            }
                            RimePressable {
                                id: chevron
                                objectName: "tileChevron"
                                // A full hitMin target in the tile's corner;
                                // the circle drawn in it is smaller.
                                anchors { top: parent.top; right: parent.right }
                                width: theme.hitMin; height: theme.hitMin
                                radius: width / 2
                                Accessible.name: btn.label + " settings"
                                onActivated: root.openTileHome(btn.homeTarget)
                                onActiveFocusChanged: if (chevron.activeFocus) flick.keepInView(btn)
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: theme.px(22); height: width; radius: width / 2
                                    color: chevron.stateLayer()
                                }
                                Text {
                                    anchors.centerIn: parent
                                    text: "󰅂"
                                    font.pixelSize: theme.fs(13)
                                    color: btn.on ? Theme.textOnAccentContainer : Theme.iconDefault
                                }
                                RimeFocusRing { target: chevron }
                            }
                        }
                    }
                }

                Grid {
                    id: tileGrid
                    objectName: "quickTileGrid"
                    anchors.left: parent.left; anchors.leftMargin: 4; y: 4   // an anchor, so a mirrored row insets the same
                    width: flick.width - 8
                    columns: 2; spacing: 6

                    readonly property real btnW: (width - spacing) / 2
                    // The token's height (72), not 85 % of the width (76): five
                    // rows of the latter ran through the card's clip mid-label.
                    readonly property real btnH: theme.tileHeight

                    TglBtn {
                        homeTarget: "network:wifi"
                        width: tileGrid.btnW; height: tileGrid.btnH
                        on: root.wifiOn && !root.hotspotOn
                        icon: (root.wifiOn && !root.hotspotOn) ? "󰤨" : "󰤭"; label: "Wi-Fi"
                        sublabel: (root.wifiOn && !root.hotspotOn) && root.wifiSSID !== "" ? root.wifiSSID : (root.hotspotOn ? "Used by Hotspot" : "")
                        onToggled: root._wifiToggle()
                    }
                    TglBtn {
                        homeTarget: "network:bluetooth"
                        width: tileGrid.btnW; height: tileGrid.btnH
                        on: root.btOn; icon: root.btOn ? "󰂱" : "󰂲"; label: "Bluetooth"
                        sublabel: root.btOn && root.btDevice !== "" ? root.btDevice : ""
                        onToggled: root._btToggle()
                    }
                    TglBtn {
                        homeTarget: "network:wifi"
                        width: tileGrid.btnW; height: tileGrid.btnH
                        on: root.airplaneOn; icon: "󰀝"; label: "Airplane Mode"
                        onToggled: root._airplaneToggle()
                    }
                    HotspotTile {
                        id: hotspotTile
                        visible: !root.declutter   // declutter-route: quick-tiles
                        width: tileGrid.btnW; height: tileGrid.btnH
                    }
                    TglBtn {
                        // NOT hidden on a capability any more. Every compositor
                        // this shell detects has a mechanism — hyprsunset on
                        // Hyprland, gammastep on labwc and niri — so the only
                        // way to reach `false` is a session the shell does not
                        // recognise, and on that one the tile says "Unsupported
                        // here" instead of disappearing. A control that vanishes
                        // is how a feature quietly stops existing on the
                        // compositor nobody tested; Caffeine next to it made the
                        // same argument first.
                        homeTarget: "nexus:appearance"
                        width: tileGrid.btnW; height: tileGrid.btnH
                        on: root.nightLightOn; icon: "󰖐"; label: "Night Light"
                        sublabel: root.nightLightSub
                        onToggled: root._nightLightToggle()
                    }
                    TglBtn {
                        width: tileGrid.btnW; height: tileGrid.btnH
                        on: root.caffeineOn; icon: "󰅶"; label: "Caffeine"
                        onToggled: root._caffeineToggle()
                    }
                    TglBtn {
                        width: tileGrid.btnW; height: tileGrid.btnH
                        on: ShellState.focusMode
                        icon: ShellState.focusMode ? "󱃕" : "󰍻"; label: "Focus Mode"
                        onToggled: FocusMode.toggle()
                    }
                    TglBtn {
                        homeTarget: "nexus:layout"
                        width: tileGrid.btnW; height: tileGrid.btnH
                        on: ShellState.dnd; icon: ShellState.dnd ? "󰂛" : "󰂚"
                        label: "Do Not Disturb"
                        onToggled: root._dndToggle()
                    }
                    TglBtn {
                        width: tileGrid.btnW; height: tileGrid.btnH
                        on:    ShellState.screenRecord || ScreenRecService.recording
                        icon:  ScreenRecService.recording ? "⏹" : "󰻂"
                        label: "Screen Recording"
                        sublabel: ScreenRecService.recording ? "Recording" : ""
                        onToggled: {
                            if (ScreenRecService.recording) {
                                ScreenRecService.stopRecording()
                            } else if (ShellState.screenRecord) {
                                ScreenRecService.cancelSetup()
                            } else {
                                Popups.closeAll()
                                ShellState.screenRecord = true
                            }
                        }
                    }
                    // Filter tile — opens picker, does not toggle directly.
                    // Only Hyprland has a fullscreen-shader hook, which is what
                    // can.screenShader answers.
                    FilterTile {
                        id: filterTile
                        visible: CompositorService.can.screenShader && !root.declutter   // declutter-route: quick-tiles
                        width: tileGrid.btnW; height: tileGrid.btnH
                    }

                    // Next to Caffeine deliberately: see the note above for
                    // why they are not the same inhibitor. Never `visible:`-d
                    // away — a machine that reports no lid says so on the tile
                    // rather than losing it, for the same reason Caffeine and
                    // Night Light are unconditional.
                    LidTile {
                        id: lidTileBtn
                        visible: !root.declutter   // declutter-route: quick-tiles
                        width: tileGrid.btnW; height: tileGrid.btnH
                    }

                    // The notepad (windows/Notepad.qml), opened where the
                    // Dashboard is. Before the plugin tiles, for the reason
                    // given there.
                    NotepadTile {
                        id: notepadTile
                        visible: !root.declutter   // declutter-route: quick-tiles
                        width: tileGrid.btnW; height: tileGrid.btnH
                    }

                    // ── Plugin tiles (roadmap §16) ────────────────────────
                    // LAST, unconditionally, so the shell's own tiles keep the
                    // positions users have muscle memory for. A plugin
                    // appearing must not move Wi-Fi.
                    //
                    // The delegate is the same TglBtn every tile above uses,
                    // which is the point of the extension point: the plugin
                    // supplies four values and the shell draws its own tile.
                    // A plugin cannot paint here, so it cannot draw something
                    // that looks like the Airplane Mode switch. Every value
                    // below has been through Manifest.quickTile(); see
                    // PluginTiles.qml.
                    Repeater {
                        model: pluginTiles.tiles

                        delegate: TglBtn {
                            required property var modelData

                            // Under Declutter shell they are in the More grid.
                            visible: !root.declutter   // declutter-route: quick-tiles
                            width: tileGrid.btnW; height: tileGrid.btnH
                            on:       modelData.on
                            icon:     modelData.icon
                            label:    modelData.label
                            sublabel: modelData.sublabel
                            onToggled: pluginTiles.toggle(modelData.pluginId)
                        }
                    }
                }

                // ── Declutter shell: More, and the grid it opens ──────────
                Loader {
                    id: moreLoader
                    active: root.declutter   // declutter-route: quick-tiles
                    anchors.left: parent.left; anchors.leftMargin: 4
                    y: tileGrid.y + tileGrid.height + tileGrid.spacing
                    width: tileGrid.width
                    sourceComponent: Column {
                        readonly property alias grid: moreGrid
                        spacing: tileGrid.spacing

                        RimePressable {
                            id: moreRow
                            objectName: "quickMoreRow"
                            width: parent.width
                            height: theme.px(32)
                            radius: theme.radiusM
                            // Hotspot, the lid and the notepad, Filter where
                            // there is a shader hook, and the plugins' tiles.
                            readonly property int count: (CompositorService.can.screenShader ? 4 : 3)
                                                         + pluginTiles.tiles.length
                            Accessible.name: (root.moreOpen ? "Fewer" : "More") + " quick settings, " + moreRow.count
                            Accessible.checkable: true
                            Accessible.checked: root.moreOpen
                            onActivated: {
                                root.moreOpen = !root.moreOpen
                                if (root.moreOpen) Qt.callLater(() => flick.keepInView(moreGrid))
                            }
                            onActiveFocusChanged: if (moreRow.activeFocus) flick.keepInView(moreRow)
                            Rectangle {
                                anchors.fill: parent; radius: parent.radius
                                color: moreRow.tint(Theme.surfaceOverlay)
                            }
                            Text {
                                anchors { left: parent.left; leftMargin: theme.px(10); verticalCenter: parent.verticalCenter }
                                text: (root.moreOpen ? "Fewer" : "More") + "  ·  " + moreRow.count
                                font.pixelSize: theme.typeCaption; font.weight: Font.Medium
                                color: Theme.textSecondary
                            }
                            Text {
                                anchors { right: parent.right; rightMargin: theme.px(10); verticalCenter: parent.verticalCenter }
                                text: root.moreOpen ? "󰅃" : "󰅀"
                                font.pixelSize: theme.fs(14)
                                color: Theme.iconDefault
                            }
                            RimeFocusRing { target: moreRow }
                        }

                        Grid {
                            id: moreGrid
                            objectName: "quickMoreGrid"
                            visible: root.moreOpen
                            width: parent.width
                            columns: 2; spacing: tileGrid.spacing
                            HotspotTile { width: tileGrid.btnW; height: tileGrid.btnH }
                            FilterTile {
                                visible: CompositorService.can.screenShader
                                width: tileGrid.btnW; height: tileGrid.btnH
                            }
                            LidTile { width: tileGrid.btnW; height: tileGrid.btnH }
                            NotepadTile { width: tileGrid.btnW; height: tileGrid.btnH }
                            Repeater {
                                model: root.declutter ? pluginTiles.tiles : []   // declutter-route: quick-tiles
                                delegate: TglBtn {
                                    required property var modelData

                                    width: tileGrid.btnW; height: tileGrid.btnH
                                    on:       modelData.on
                                    icon:     modelData.icon
                                    label:    modelData.label
                                    sublabel: modelData.sublabel
                                    onToggled: pluginTiles.toggle(modelData.pluginId)
                                }
                            }
                        }
                    }
                }
            }

            // Where the window is in the list, while there is more than it shows.
            Rectangle {
                objectName: "quickTileScrollBar"
                visible: gridBox.scrolls
                x: gridBox.width + theme.px(4)
                y: flick.y + 4 + flick.visibleArea.yPosition * (flick.height - 8)
                width: theme.px(3)
                height: flick.visibleArea.heightRatio * (flick.height - 8)
                radius: width / 2
                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.22)
            }
        }
    }

    // ── Filter picker popup ───────────────────────────────────────────────────
    // Floats above the bottom-right tile. z:20 renders it over the grid.
    // Anchored bottom-right of the StatCard's inner area.
    Rectangle {
        id: filterPicker
        visible:  root.filterPickerOpen
        z:        20
        
        onVisibleChanged: {
            if (visible) {
                forceActiveFocus()
            } else {
                root.forceActiveFocus()
            }
        }

        Keys.onEscapePressed: function(event) {
            root.filterPickerOpen = false
            event.accepted = true // <--- Prevents the dashboard from closing
        }

        anchors {
            right:        parent.right
            bottom:       parent.bottom
            rightMargin:  12
            bottomMargin: 12
        }

        width:  180
        // Height fits "Off" row + all shader rows, capped at 280
        height: Math.min(280, pickerCol.implicitHeight + 16)
        radius: theme.cornerRadius

        color: Qt.rgba(
            Math.min(1, Theme.background.r + 0.05),
            Math.min(1, Theme.background.g + 0.05),
            Math.min(1, Theme.background.b + 0.05),
            0.98)
        border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.10)
        border.width: 1

        // Subtle entrance scale + fade
        opacity: root.filterPickerOpen ? 1 : 0
        scale:   root.filterPickerOpen ? 1 : 0.95
        Behavior on opacity { MotionFade {} }
        Behavior on scale   { MotionMove { role: "surfaceEnterSmall"; curve: Motion.fastSpatial } }
        transformOrigin: Item.BottomRight

        // Dismiss when clicking outside the picker
        MouseArea {
            anchors.fill: parent
            // Swallow clicks so they don't fall through to tiles below
            onClicked: {} // intentionally empty — keeps picker open on internal clicks
        }

        Flickable {
            anchors { fill: parent; margins: 8 }
            contentWidth:   width
            contentHeight:  pickerCol.implicitHeight
            clip:           true
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: pickerCol
                width: parent.width
                spacing: 2

                // Header label
                SectionLabel {
                    width: parent.width
                    text: "Shader"
                    leftPadding: 4
                    bottomPadding: 4
                }

                // "Off" row — always first
                RimePressable {
                    id: offBtn
                    width:  parent.width
                    height: 28
                    radius: 6; hitMargin: 2
                    property bool isActive: root.currentFilter === ""
                    Accessible.checkable: true
                    Accessible.checked: offBtn.isActive
                    Accessible.name: "Filter off"
                    onActivated: root._filterApply("")

                    Rectangle {
                        anchors.fill: parent; radius: parent.radius
                        color: offBtn.isActive
                            ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.14)
                            : offBtn.hovered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.07) : "transparent"
                        Behavior on color { MotionColor { role: "state" } }
                    }

                    Row {
                        anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                        spacing: 8
                        Text {
                            text:           offBtn.isActive ? "●" : "○"
                            font.pixelSize: theme.fs(9)
                            color: offBtn.isActive ? Theme.active : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.30)
                            anchors.verticalCenter: parent.verticalCenter
                            Behavior on color { MotionColor { role: "state" } }
                        }
                        Text {
                            text:           "Off"
                            font.pixelSize: theme.fs(12)
                            color: offBtn.isActive ? Theme.active : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.65)
                            anchors.verticalCenter: parent.verticalCenter
                            Behavior on color { MotionColor { role: "state" } }
                        }
                    }
                    RimeFocusRing { target: offBtn }
                }

                // Divider
                Rectangle {
                    width: parent.width; height: 1
                    color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.07)
                }

                // Shader rows — populated by hyprshade ls
                Repeater {
                    model: root.filterList
                    delegate: RimePressable {
                        id: shaderBtn
                        required property string modelData
                        property bool isActive: root.currentFilter === modelData

                        width:  pickerCol.width
                        height: 28
                        radius: 6; hitMargin: 2
                        Accessible.checkable: true
                        Accessible.checked: shaderBtn.isActive
                        Accessible.name: "Filter: " + modelData
                        onActivated: root._filterApply(modelData)

                        Rectangle {
                            anchors.fill: parent; radius: parent.radius
                            color: shaderBtn.isActive
                                ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.14)
                                : shaderBtn.hovered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.07) : "transparent"
                            Behavior on color { MotionColor { role: "state" } }
                        }

                        Row {
                            anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                            spacing: 8
                            Text {
                                text:           shaderBtn.isActive ? "●" : "○"
                                font.pixelSize: theme.fs(9)
                                color: shaderBtn.isActive ? Theme.active : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.30)
                                anchors.verticalCenter: parent.verticalCenter
                                Behavior on color { MotionColor { role: "state" } }
                            }
                            Text {
                                text:           modelData
                                font.pixelSize: theme.fs(12)
                                color: shaderBtn.isActive ? Theme.active : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.65)
                                anchors.verticalCenter: parent.verticalCenter
                                elide: Text.ElideRight
                                width: pickerCol.width - 38
                                Behavior on color { MotionColor { role: "state" } }
                            }
                        }
                        RimeFocusRing { target: shaderBtn }
                    }
                }

                // Empty state — shown while hyprshade ls is still running
                Text {
                    width:   parent.width
                    visible: root.filterList.length === 0
                    text:    "Loading…"
                    font.pixelSize: theme.fs(11)
                    color:   Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.25)
                    horizontalAlignment: Text.AlignHCenter
                    topPadding: 4
                }
            }
        }
    }

    // Tap outside the picker to close it
    TapHandler {
        enabled: root.filterPickerOpen
        onTapped: root.filterPickerOpen = false
    }
}
