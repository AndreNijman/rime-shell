import QtQuick
import Quickshell
import Quickshell.Io
import "../../"

// Wi-Fi without a face: the networks nmcli lists, joining, leaving and forgetting
// one, and the radio. The classic tab (popups/WifiTab.qml) and the new top bar's
// panel (bar/panels/WifiPage.qml) draw it.
//
// Joining tries without a password first. When that fails the network is in
// `needsPassword` and is `expandSsid`, the one that asks. Enterprise (802.1X)
// networks get a user name too and are saved as a PEAP/MSCHAPv2 profile.
Item {
    id: root
    visible: false

    // In front of somebody, and done opening: the time to read things again.
    property bool looking: false
    property bool present: true          // there is a Wi-Fi adapter
    property string refused: ""          // the network that did not take what was typed

    property var    networks:      []
    property var    needsPassword: ({})
    property bool   scanning:      false
    // What the scan in flight has read so far (see scanProc).
    property var    scanBuf:       []
    property bool   wifiEnabled:   true
    property string connectingTo:  ""
    property string forgetSsid:    ""
    property string expandSsid:    ""

    readonly property var current: {
        for (var i = 0; i < networks.length; i++)
            if (networks[i].inUse) return networks[i]
        return null
    }
    readonly property var available: {
        var r = []
        for (var i = 0; i < networks.length; i++)
            if (!networks[i].inUse) r.push(networks[i])
        return r
    }

    Connections {
        target: Popups
        function onNetworkOpenChanged() {
            if (Popups.networkOpen) {
                root.forgetSsid    = ""
                root.expandSsid    = ""
                root.connectingTo  = ""
                root.needsPassword = ({})
                root.refused       = ""
            }
        }
    }
    // The scan once the panel is up, not as it starts to open.
    onLookingChanged: if (root.looking) { root.checkRadio(); root.scan(false) }

    Process {
        id: scanProc
        command: []
        running: false
        stdout: SplitParser {
            onRead: function(line) {
                var t = line.trim()
                if (t === "") return
                var lastC = t.lastIndexOf(":")
                if (lastC < 0) return
                var security  = t.substring(lastC + 1)
                var t2        = t.substring(0, lastC)
                var secC      = t2.lastIndexOf(":")
                if (secC < 0) return
                var signalStr = t2.substring(secC + 1)
                var t3        = t2.substring(0, secC)
                var firstC    = t3.indexOf(":")
                if (firstC < 0) return
                var inUseStr  = t3.substring(0, firstC)
                var ssid      = t3.substring(firstC + 1).replace(/\\:/g, ":")
                if (ssid === "" || ssid === "--") return
                var inUse   = inUseStr.trim() === "*"
                var signal  = parseInt(signalStr.trim()) || 0
                var secured = security.trim() !== "" && security.trim() !== "--"
                // nmcli prints enterprise security as e.g. "WPA2 802.1X"
                var enterprise = security.trim().indexOf("802.1X") >= 0
                var nets = root.scanBuf.slice()
                var found = false
                for (var i = 0; i < nets.length; i++) {
                    if (nets[i].ssid === ssid) {
                        if (inUse || signal > nets[i].signal)
                            nets[i] = { ssid: ssid, signal: signal, secured: secured, inUse: inUse, enterprise: enterprise }
                        found = true; break
                    }
                }
                if (!found) nets.push({ ssid: ssid, signal: signal, secured: secured, inUse: inUse, enterprise: enterprise })
                root.scanBuf = nets
            }
        }
        // The list on screen is replaced once, when the scan has finished — it
        // used to be emptied when the scan STARTED and refilled line by line,
        // so every refresh (one runs as the panel finishes opening) blanked
        // the list to "Searching" and poured it back in a beat later.
        onRunningChanged: if (!running) {
            root.networks = root.scanBuf
            root.scanning = false
        }
    }

    // First attempt — captures stderr to detect secret requirement
    Process {
        id: connectProc
        command: []
        running: false
        property string _ssid: ""
        stderr: StdioCollector { id: connectStderr }
        onExited: function(code, status) {
            if (code === 0) {
                // Success — clear password state and close the field
                var np = Object.assign({}, root.needsPassword)
                delete np[connectProc._ssid]
                root.needsPassword = np
                root.expandSsid    = ""
            } else {
                var err = connectStderr.text.toLowerCase()
                if (err.indexOf("secret") >= 0 || err.indexOf("password") >= 0
                        || err.indexOf("no network") < 0) {
                    var np2 = Object.assign({}, root.needsPassword)
                    np2[connectProc._ssid] = true
                    root.needsPassword = np2
                    root.expandSsid    = connectProc._ssid
                }
            }
            root.connectingTo = ""
            root.scan(false)
        }
    }

    Process {
        id: passProc
        command: []
        running: false
        property string _ssid: ""
        // A password goes in on stdin: a command line can be read by every
        // program that runs here.
        property string secret: ""
        stdinEnabled: true
        onStarted: { write(secret + "\n"); secret = ""; stdinEnabled = false }
        stderr: StdioCollector { id: passStderr }
        onExited: function(code, status) {
            stdinEnabled = true
            root.refused = code !== 0 ? passProc._ssid : ""
            if (code !== 0 && passProc._ssid !== "") {
                // Failed — re-expand the row so the user can fix and retry
                var np = Object.assign({}, root.needsPassword)
                np[passProc._ssid] = true
                root.needsPassword = np
                root.expandSsid    = passProc._ssid
            } else {
                root.expandSsid = ""
            }
            passProc._ssid     = ""
            root.connectingTo = ""
            root.scan(false)
        }
    }

    Process {
        id: actionProc
        command: []
        running: false
        onRunningChanged: if (!running) {
            root.connectingTo  = ""
            root.forgetSsid    = ""
            root.expandSsid    = ""
            root.needsPassword = ({})
            root.scan(false)
        }
    }

    // nmtui needs a terminal: the user's default one, through the shell's one
    // terminal launcher (src/scripts/rime-terminal.sh — xdg-terminal-exec
    // first, then $TERMINAL and the emulators it knows, each with its own exec
    // flag). It sends the "No terminal found" notification itself.
    Process {
        id: nmtuiProc
        command: ["sh", Quickshell.shellDir + "/src/scripts/rime-terminal.sh", "nmtui"]
        running: false
    }

    Process {
        id: radioProc; command: []; running: false
        onRunningChanged: if (!running) root.checkRadio()
    }

    Process {
        id: radioCheckProc
        command: ["bash", "-c", "nmcli radio wifi"]
        running: false
        stdout: SplitParser {
            onRead: function(line) { root.wifiEnabled = line.trim() === "enabled" }
        }
    }

    // No line at all: the machine has no Wi-Fi.
    Process {
        id: deviceProc
        command: ["bash", "-c", "nmcli -g DEVICE,TYPE dev 2>/dev/null | grep -c ':wifi$'"]
        stdout: StdioCollector { onStreamFinished: root.present = text.trim() !== "0" }
    }

    function openSettings() { nmtuiProc.running = false; nmtuiProc.running = true }

    function checkRadio() { radioCheckProc.running = false; radioCheckProc.running = true; deviceProc.running = true }

    function setWifiEnabled(on) {
        root.wifiEnabled = on
        radioProc.command = ["bash", "-c", "nmcli radio wifi " + (on ? "on" : "off")]
        radioProc.running = false; radioProc.running = true
    }

    function scan(rescan) {
        if (scanning || !root.wifiEnabled) return
        scanning = true; scanBuf = []
        scanProc.command = ["bash", "-c",
            "nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY dev wifi list " +
            (rescan ? "--rescan yes" : "--rescan no") + " 2>/dev/null"]
        scanProc.running = false; scanProc.running = true
    }

    function disconnect() {
        actionProc.command = ["bash", "-c",
            // By its id: a name may have a colon in it.
            "nmcli con down \"$(nmcli -g UUID,TYPE con show --active" +
            " | awk -F: '$2==\"802-11-wireless\"{print $1; exit}')\" 2>/dev/null"]
        actionProc.running = false; actionProc.running = true
    }

    // For the commands below. `saved SSID` says which profiles there are for a
    // network, by its real name (-e no: nmcli writes a colon as "\\:").
    // `drop SSID` removes them. A first connection that fails leaves its
    // profile behind, and nmcli then fails on that one, whatever the password
    // (seen with 1.54: "key-mgmt: property is missing"). So what an attempt
    // made goes when it fails; a profile that was there before never does.
    readonly property string _sh:
        "saved() { nmcli -g UUID,TYPE con show 2>/dev/null | awk -F: '$2==\"802-11-wireless\"{print $1}' | " +
        "while read -r u; do [ \"$(nmcli -e no -g 802-11-wireless.ssid con show \"$u\" 2>/dev/null </dev/null)\" = \"$1\" ] && echo \"$u\"; done; }; " +
        "drop() { for u in $(saved \"$1\"); do nmcli con delete uuid \"$u\" >/dev/null 2>&1; done; }; "

    function forget(ssid) {
        actionProc.running = false
        forgetSsid = ""
        actionProc.command = ["bash", "-c", root._sh + "drop \"$1\"", "--", ssid]
        actionProc.running = true
    }

    function connectFirst(ssid) {
        connectingTo = ssid; expandSsid = ""
        connectProc._ssid = ssid
        connectProc.command = ["bash", "-c", root._sh +
            "had=$(saved \"$1\"); " +
            "for u in $had; do nmcli con up uuid \"$u\" 2>&1 && exit 0; done; " +
            "[ -z \"$had\" ] || exit 4; " +
            "nmcli dev wifi connect \"$1\" 2>&1 && exit 0; " +
            "drop \"$1\"; exit 4",
            "--", ssid]
        connectProc.running = false; connectProc.running = true
    }

    function connectWithPassword(ssid, password) {
        connectingTo = ssid; expandSsid = ""
        var np = Object.assign({}, root.needsPassword)
        delete np[ssid]
        root.needsPassword = np
        root._join(ssid, "", password)
    }

    // A network that does not send its name.
    function connectHidden(ssid, password) {
        connectingTo = ssid; expandSsid = ""
        root._join(ssid, "hidden yes", password)
    }

    // A saved network whose password has changed keeps its profile and gets the
    // new one. One with no key settings at all is what an older Shell's failed
    // try left behind: a password cannot be put into it, so it makes way.
    function _join(ssid, how, password) {
        passProc._ssid = ssid
        passProc.command = ["bash", "-c", root._sh +
            "IFS= read -r pw; " +
            "[ -z \"$pw\" ] || for u in $(saved \"$1\"); do " +
            "[ -n \"$(nmcli -g 802-11-wireless-security.key-mgmt con show \"$u\" 2>/dev/null)\" ] || nmcli con delete uuid \"$u\" >/dev/null 2>&1; done; " +
            "had=$(saved \"$1\"); " +
            "for u in $had; do nmcli con up uuid \"$u\" passwd-file <(printf '802-11-wireless-security.psk:%s\\n' \"$pw\") >/dev/null 2>&1 && exit 0; done; " +
            "[ -z \"$had\" ] || exit 4; " +
            "printf '%s\\n' \"$pw\" | nmcli --ask dev wifi connect \"$1\" " + how + " >/dev/null 2>&1 && exit 0; " +
            "drop \"$1\"; exit 4",
            "--", ssid]
        root._ask(password)
    }

    function _ask(password) {
        root.refused = ""
        passProc.running = false
        passProc.secret = password
        passProc.running = true
    }

    // WPA2-Enterprise (802.1X): school/university networks are almost always
    // PEAP/MSCHAPv2. `con add` saves a profile (nmcli autoconnects it from
    // then on), so subsequent connections are automatic. Any stale profile
    // from a failed earlier attempt is replaced first. `con up` hands over the
    // password, which NetworkManager keeps in the profile.
    function connectEnterprise(ssid, identity, password) {
        connectingTo = ssid; expandSsid = ""
        var np = Object.assign({}, root.needsPassword)
        delete np[ssid]
        root.needsPassword = np
        passProc._ssid = ssid
        passProc.command = ["bash", "-c",
            "nmcli con delete \"$1\" 2>/dev/null; " +
            "nmcli con add type wifi con-name \"$1\" ssid \"$1\" -- " +
            "wifi-sec.key-mgmt wpa-eap " +
            "802-1x.eap peap " +
            "802-1x.phase2-auth mschapv2 " +
            "802-1x.identity \"$2\" >/dev/null 2>&1 || exit 1; " +
            // It asks for both, though the profile has the name already.
            "IFS= read -r pw; nmcli con up id \"$1\" passwd-file <(printf '802-1x.identity:%s\\n802-1x.password:%s\\n' \"$2\" \"$pw\") >/dev/null 2>&1 && exit 0; " +
            "nmcli con delete id \"$1\" >/dev/null 2>&1; exit 4",
            "--", ssid, identity]
        root._ask(password)
    }

    Component.onCompleted: { checkRadio(); scan(false) }
}
