import QtQuick
import Quickshell.Io
import "../../"

// VPN without a face: WireGuard connections via nmcli + the sing-box
// VLESS/Reality tunnel. The classic tab (popups/VPNTab.qml) and the new top
// bar's panel (bar/panels/VpnPage.qml) draw it.
//
// Rules:
//  • Only one connection active at a time. Requesting a new one disconnects
//    the current first (in the same bash command so there is no gap).
//    sing-box and WireGuard are mutually exclusive too.
//  • No autoconnect: all WireGuard profiles have connection.autoconnect disabled
//    on first load to prevent boot reconnect.
//  • Kill switch: turning it on takes every tunnel down at once. It blocks no
//    traffic: that needs a firewall rule, which needs root.
//  • Notifications: notify-send on connect, disconnect, and failure.
//  • ShellState.vpnActive / vpnConnecting / vpnName reflect current status
//    so the bar icon can react.
//
// sing-box backend (systemd):
//  • system service sing-box.service — shipped disabled so it never autostarts;
//    toggled on demand via `systemctl start|stop sing-box.service`.
//  • Passwordless without sudo: a polkit rule (dots-extra/polkit/
//    49-rime-shell-singbox.rules) lets an active local session start/stop ONLY
//    this unit (org.freedesktop.systemd1.manage-units scoped to
//    sing-box.service). Status is read with `systemctl is-active` (no auth).
//  • /etc/sing-box/config.json — VLESS/Reality tun (sb-tun, auto/strict route).
//  • Connect = systemctl start → wait for the sb-tun device → verify egress via
//    the tunnel (api.ipify.org). If egress fails the service is stopped again
//    automatically so traffic is never left black-holed.
Item {
    id: root
    visible: false

    // In front of somebody, and done opening: the time to read things again.
    property bool looking: false

    // ── State ─────────────────────────────────────────────────────────────────
    property var    connections:  []     // [{name, active, busy}]
    property var    buf:          []
    property bool   loading:      false
    property bool   killSwitch:   false  // persisted in-memory; toggle in UI
    property string pendingName:  ""     // name being connected (for notif)
    property string activeName:   ""     // currently active connection name

    // ── sing-box state ────────────────────────────────────────────────────────
    property bool   sbActive:  false
    property bool   sbBusy:    false
    property string sbEgress:  ""       // egress IP through the tunnel

    // ── Disable autoconnect for all WireGuard profiles on first load ──────────
    // Runs once at startup. Safe to re-run (idempotent nmcli modify).
    Process {
        id: disableAutoconnectProc
        command: ["bash", "-c",
            "nmcli -t -f NAME,TYPE con show" +
            " | awk -F: '$2==\"wireguard\"{print $1}'" +
            " | while IFS= read -r name; do" +
            "     nmcli con modify \"$name\" connection.autoconnect no 2>/dev/null;" +
            "   done"]
        running: false
    }

    // ── List WireGuard connections ─────────────────────────────────────────────
    Process {
        id: wgProc
        running: false
        command: ["sh", "-c",
            "nmcli -t -f NAME,TYPE,ACTIVE con show" +
            " | awk -F: '$2==\"wireguard\"{print $1 \"|\" ($3==\"yes\" ? \"active\" : \"inactive\")}'"]
        stdout: SplitParser {
            onRead: function(data) {
                var line = data.trim()
                if (!line) return
                var sep = line.lastIndexOf("|")
                if (sep < 0) return
                root.buf = root.buf.concat([{
                    name:   line.substring(0, sep),
                    active: line.substring(sep + 1) === "active",
                    busy:   false
                }])
            }
        }
        onExited: function(code, status) {
            var buf = root.buf.slice()

            // Only mark busy for connections whose proc is STILL running.
            // Previously we carried busy from connections which caused the row
            // to stay "Connecting…" forever after the proc already finished.
            var connectingName    = connectProc.running    ? connectProc._name    : ""
            var disconnectingName = disconnectProc.running ? disconnectProc._name : ""

            buf.sort(function(a, b) { return a.name.localeCompare(b.name) })
            for (var j = 0; j < buf.length; j++) {
                if (buf[j].name === connectingName || buf[j].name === disconnectingName)
                    buf[j].busy = true
            }

            root.buf         = []
            root.connections = buf
            root.loading     = false

            // Sync ShellState
            var active = buf.filter(function(c) { return c.active })
            if (active.length > 0) {
                root.activeName = active[0].name
                ShellState.updateVpnState(true, connectProc.running, active[0].name)
            } else {
                root.activeName = ""
                if (connectProc.running) {
                    ShellState.updateVpnState(false, true, connectProc._name)
                } else {
                    // Do not erase an external NetworkManager VPN that this
                    // WireGuard-only page does not manage.
                    var managed = ShellState.vpnName === "sing-box"
                        || buf.some(function(c) { return c.name === ShellState.vpnName })
                    if (managed)
                        ShellState.updateVpnState(false, false, "")
                }
            }
        }
    }

    // ── Connect process ────────────────────────────────────────────────────────
    // Disconnects any active WireGuard first, then brings up the requested one.
    // Kill switch is applied/removed as part of the same flow.
    Process {
        id: connectProc
        running: false
        command: []
        property string _name: ""

        stderr: StdioCollector { id: connectStderr }

        onExited: function(code, status) {
            if (code === 0) {
                // Immediately reflect connected state without waiting for wgProc
                var cname = connectProc._name
                var cons = root.connections.slice()
                for (var i = 0; i < cons.length; i++) {
                    var isTarget = cons[i].name === cname
                    cons[i] = {
                        name:   cons[i].name,
                        active: isTarget,
                        busy:   false
                    }
                }
                root.connections = cons
                ShellState.updateVpnState(true, false, cname)

                root.notify(
                    "VPN Connected",
                    "󰦝  " + cname + " is now active.\nYour traffic is encrypted.",
                    "normal"
                )
            } else {
                // Failure — clear busy on all, reset ShellState
                var cons2 = root.connections.slice()
                for (var j = 0; j < cons2.length; j++)
                    cons2[j] = { name: cons2[j].name, active: cons2[j].active, busy: false }
                root.connections = cons2

                ShellState.updateVpnState(false, false, "")

                root.notify(
                    "VPN Failed",
                    "Could not connect to " + connectProc._name + ".\n" + connectStderr.text.trim(),
                    "critical"
                )
            }
            root.refresh()
        }
    }

    // ── Disconnect process ─────────────────────────────────────────────────────
    Process {
        id: disconnectProc
        running: false
        command: []
        property string _name: ""

        onExited: function(code, status) {
            // Immediately reflect disconnected state
            var dname = disconnectProc._name
            var cons = root.connections.slice()
            for (var i = 0; i < cons.length; i++)
                cons[i] = { name: cons[i].name, active: false, busy: false }
            root.connections = cons

            ShellState.updateVpnState(false, false, "")

            root.notify(
                "VPN Disconnected",
                "󰦝  " + dname + " has been disconnected.",
                "low"
            )
            root.refresh()
        }
    }

    // ── sing-box: status ──────────────────────────────────────────────────────
    Process {
        id: sbStatusProc
        running: false
        // is-active is a read-only query — no polkit/sudo needed. Prints
        // "active" when the unit is up; inactive/failed/activating/unknown
        // (all treated as down) otherwise.
        command: ["systemctl", "is-active", "sing-box.service"]
        stdout: StdioCollector {
            onStreamFinished: {
                var up = text.trim() === "active"
                if (root.sbActive !== up) root.sbActive = up
                if (!up) root.sbEgress = ""
                root.syncShellState()
            }
        }
    }

    // ── sing-box: connect ─────────────────────────────────────────────────────
    // Downs any WireGuard first, brings the service up, waits for the sb-tun
    // device, then verifies real egress through the tunnel. Any failure rolls
    // the service back down so traffic is never left black-holed.
    Process {
        id: sbConnectProc
        running: false
        command: []
        stdout: StdioCollector { id: sbConnectOut }

        onExited: function(code, status) {
            root.sbBusy = false
            if (code === 0) {
                var m = sbConnectOut.text.match(/EGRESS:([0-9a-fA-F.:]+)/)
                root.sbEgress = m ? m[1] : ""
                root.sbActive = true
                root.notify(
                    "VPN Connected",
                    "󰖂  sing-box tunnel is up.\nEgress: " + (root.sbEgress || "unknown"),
                    "normal"
                )
            } else {
                root.sbActive = false
                root.sbEgress = ""
                var out  = sbConnectOut.text
                var why  = out.indexOf("SV_UP_FAIL") >= 0 ? "Could not start the sing-box service."
                         : out.indexOf("TUN_FAIL")   >= 0 ? "Tunnel device never appeared."
                         : out.indexOf("NO_EGRESS")  >= 0 ? "No traffic through the tunnel — rolled back."
                         : "Unknown failure."
                root.notify("VPN Failed", "sing-box: " + why, "critical")
            }
            root.syncShellState()
            root.refresh()
        }
    }

    // ── sing-box: disconnect ──────────────────────────────────────────────────
    Process {
        id: sbDisconnectProc
        running: false
        command: ["systemctl", "stop", "sing-box.service"]
        onExited: function(code, status) {
            root.sbBusy   = false
            root.sbActive = false
            root.sbEgress = ""
            root.notify("VPN Disconnected", "󰖂  sing-box tunnel is down.", "low")
            root.syncShellState()
            root.refresh()
        }
    }

    function sbConnect() {
        if (sbConnectProc.running || sbDisconnectProc.running
            || connectProc.running || disconnectProc.running) return
        root.sbBusy = true
        ShellState.updateVpnState(false, true, "sing-box")
        sbConnectProc.command = ["bash", "-c",
            // 1. Mutual exclusion: down all active WireGuard connections
            "nmcli -g NAME,TYPE connection show --active" +
            " | awk -F: '$2==\"wireguard\"{print $1}'" +
            " | xargs -r -d '\\n' -I {} nmcli connection down \"{}\"; " +
            // 2. Bring the service up (polkit-authorized, no password)
            "systemctl start sing-box.service || { echo SV_UP_FAIL; exit 1; }; " +
            // 3. Wait for the tun device
            "for i in $(seq 1 14); do sleep 0.5; ip link show sb-tun >/dev/null 2>&1 && break; done; " +
            "ip link show sb-tun >/dev/null 2>&1 || { systemctl stop sing-box.service; echo TUN_FAIL; exit 1; }; " +
            // 4. Verify egress through the tunnel (auto_route is live now)
            "sleep 1; EG=$(curl -s -m 8 https://api.ipify.org || true); " +
            "if [ -z \"$EG\" ]; then systemctl stop sing-box.service; echo NO_EGRESS; exit 1; fi; " +
            "echo \"EGRESS:$EG\""]
        sbConnectProc.running = false
        sbConnectProc.running = true
    }

    function sbDisconnect() {
        if (sbConnectProc.running || sbDisconnectProc.running) return
        root.sbBusy = true
        sbDisconnectProc.running = false
        sbDisconnectProc.running = true
    }

    // ShellState from the combined WireGuard + sing-box picture
    function syncShellState() {
        var wgActive = root.connections.some(function(c) { return c.active })
        if (root.sbActive && !wgActive) {
            ShellState.updateVpnState(true, false, "sing-box")
        } else if (!wgActive && !root.sbActive
                   && !connectProc.running && !sbConnectProc.running) {
            var managed = ShellState.vpnName === "sing-box"
                || root.connections.some(function(c) { return c.name === ShellState.vpnName })
            if (managed)
                ShellState.updateVpnState(false, false, "")
        }
    }

    // ── Kill switch — nmcli only, no pkexec/nftables ──────────────────────────
    // When enabled: downs all active WireGuard connections via nmcli.
    // No root required. Toggle reflects immediately in UI.
    Process {
        id: killSwitchProc
        running: false
        command: []
        onExited: function(code, status) {
            // After kill switch fires, refresh to reflect new state
            root.refresh()
        }
    }

    // ── notify-send process ────────────────────────────────────────────────────
    Process {
        id: notifyProc
        running: false
        command: []
    }

    // ── nmcli monitor — debounced refresh ─────────────────────────────────────
    Process {
        id: monitorProc
        // Started once the panel has settled, not under its open (UI/UX Phase 22).
        running: root.looking
        command: ["nmcli", "monitor"]
        stdout: SplitParser {
            onRead: function(data) { monitorDebounce.restart() }
        }
    }

    Timer {
        id: monitorDebounce
        interval: 600; repeat: false
        onTriggered: root.refresh()
    }

    // Also poll every 8s while popup is open to catch external changes
    Timer {
        interval: 8000; repeat: true; running: root.looking
        onTriggered: root.refresh()
    }

    // ── Logic ─────────────────────────────────────────────────────────────────

    function refresh() {
        // sing-box status is cheap — poll it on every refresh
        if (!sbConnectProc.running && !sbDisconnectProc.running) {
            sbStatusProc.running = false
            sbStatusProc.running = true
        }
        if (wgProc.running) return
        root.loading  = true
        root.buf      = []
        wgProc.running = false
        wgProc.running = true
    }

    function notify(title, body, urgency) {
        // urgency: "low" | "normal" | "critical"
        notifyProc.command = [
            "notify-send",
            "--app-name=Rime Shell",
            "--urgency=" + urgency,
            "--icon=network-vpn",
            title,
            body
        ]
        notifyProc.running = false
        notifyProc.running = true
    }

    function applyKillSwitch() {
        // Down the sing-box tunnel + all active WireGuard connections
        killSwitchProc.command = ["bash", "-c",
            "systemctl stop sing-box.service 2>/dev/null; " +
            "nmcli -g NAME,TYPE connection show --active" +
            " | awk -F: '$2==\"wireguard\" {print $1}'" +
            " | xargs -r -d '\\n' -I {} nmcli connection down \"{}\""]
        killSwitchProc.running = false
        killSwitchProc.running = true

        // Update state immediately
        root.sbActive = false
        root.sbEgress = ""
        ShellState.updateVpnState(false, false, "")
    }

    function removeKillSwitch() {
        // Nothing to undo — nmcli disconnect is the action itself.
        // Just update state; user reconnects manually if desired.
        root.killSwitch = false
    }

    function connect(name) {
        if (connectProc.running || disconnectProc.running) return

        // Capture currently active names BEFORE marking anything busy
        var activeNames = root.connections
            .filter(function(c) { return c.active })
            .map(function(c) { return c.name })

        // Mark ONLY the selected connection and the currently active one as busy.
        // All other connections remain untouched.
        var cons = root.connections.slice()
        for (var i = 0; i < cons.length; i++) {
            var isBusy = cons[i].name === name
                      || activeNames.indexOf(cons[i].name) >= 0
            if (isBusy)
                cons[i] = { name: cons[i].name, active: cons[i].active, busy: true }
        }
        root.connections = cons

        ShellState.updateVpnState(false, true, name)

        connectProc._name = name

        // Down the sing-box tunnel and any active WireGuard first (mutual
        // exclusion), then bring up the requested connection
        var downCmd = "systemctl stop sing-box.service 2>/dev/null; " +
            "nmcli -g NAME,TYPE connection show --active" +
            " | awk -F: '$2==\"wireguard\" {print $1}'" +
            " | xargs -r -d '\\n' -I {} nmcli connection down \"{}\""

        root.sbActive = false
        root.sbEgress = ""
        connectProc.command = ["bash", "-c",
            downCmd + "; nmcli con up \"$1\" 2>&1", "--", name]
        connectProc.running = false
        connectProc.running = true
    }

    function disconnect(name) {
        if (connectProc.running || disconnectProc.running) return

        var cons = root.connections.slice()
        for (var i = 0; i < cons.length; i++)
            if (cons[i].name === name)
                cons[i] = { name: cons[i].name, active: cons[i].active, busy: true }
        root.connections = cons

        disconnectProc._name   = name
        disconnectProc.command = ["bash", "-c",
            "nmcli con down \"$1\" 2>/dev/null", "--", name]
        disconnectProc.running = false
        disconnectProc.running = true
    }

    function toggleKillSwitch() {
        if (root.killSwitch) {
            // Turning off — just clear the flag, no action needed
            root.killSwitch = false
        } else {
            // Turning on — immediately down all active WireGuard connections
            root.killSwitch = true
            // Only act on connections this tab manages. ShellState also sees
            // external NetworkManager VPNs for the bar indicator.
            if (root.sbActive || root.connections.some(function(c) { return c.active })
                || connectProc.running || sbConnectProc.running)
                root.applyKillSwitch()
        }
    }

    // The refresh once the panel is up, not as it starts to open (UI/UX Phase 22).
    onLookingChanged: if (root.looking) root.refresh()

    Component.onCompleted: {
        // Disable autoconnect for all WireGuard profiles silently
        disableAutoconnectProc.running = true
        root.refresh()
    }
}
