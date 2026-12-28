pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../"
import "../services"

// ─────────────────────────────────────────────────────────────────────────────
// PhoneIdle — hypridle, run with the time chosen in Settings → Display.
//
// hypridle decides when the phone is idle, because it alone sees every kind of
// inhibitor; it reads its times once, from a file. So dots-extra/mobile/
// hypridle.conf is the template, and this writes a copy with the chosen times
// and starts hypridle on it, again when they change. It goes with the shell;
// one that a killed shell left behind goes as the next one starts, or both would
// dim and lock.
// ─────────────────────────────────────────────────────────────────────────────
Singleton {
    id: root
    property string problem: ""
    readonly property int timeout: SettingsService.screenTimeout
    readonly property bool due: SettingsService._loaded && (Quickshell.env("XDG_RUNTIME_DIR") || "") !== ""
    onDueChanged: root._again()
    onTimeoutChanged: root._again()

    // Dimmed for the last quarter, at most the last 15 s.
    function dimAt(s) { return s - Math.min(15, Math.max(3, Math.round(s / 4))) }

    property bool _stopping: false
    function _again() {
        if (!root.due) return
        if (_proc.running) { root._stopping = true; _proc.running = false; return }
        root._start()
    }
    function _start() {
        _proc.command = ["sh", "-c",
            'd="$XDG_RUNTIME_DIR/rime-shell"; mkdir -p "$d"; ' +
            '{ read -r old < "$d/hypridle.pid" && [ "$(cat "/proc/$old/comm")" = hypridle ] && kill "$old"; } 2>/dev/null; ' +
            'sed -e "s/^\\( *timeout = \\)DIM\\$/\\1$2/" -e "s/^\\( *timeout = \\)OFF\\$/\\1$3/" "$1" > "$d/hypridle.conf" && ' +
            'echo $$ > "$d/hypridle.pid" && ' +
            'exec hypridle -c "$d/hypridle.conf"',
            "sh", Quickshell.shellDir + "/dots-extra/mobile/hypridle.conf", String(root.dimAt(root.timeout)), String(root.timeout)]
        _proc.running = true
    }
    property int _fails: 0
    readonly property Process _proc: Process {
        onStarted: root.problem = ""
        onExited: code => {
            if (root._stopping) { root._stopping = false; root._fails = 0; root._start(); return }
            // A phone that never locks is worth more than one more try.
            root.problem = "The screen will not turn off by itself: hypridle ended with " + code
            console.warn("rime-mobile: hypridle ended with " + code)
            root._fails += 1
            if (root._fails < 5) _retry.start()
        }
    }
    readonly property Timer _retry: Timer { interval: 2000 * root._fails; onTriggered: if (!root._proc.running) root._start() }
}
