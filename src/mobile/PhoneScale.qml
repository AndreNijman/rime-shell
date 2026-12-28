pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../"
import "../services"

// The size of everything in apps (Settings → Display): the compositor's scale
// on the phone's own panel. The three sizes offered land 1080x2400 on whole
// pixels. The shell sizes itself from the width, so it looks the same at each.
//
// And how often the panel draws: as often as it can at its own size, for a
// finger's sake, and as seldom with the battery saver on.
Singleton {
    id: root
    property string problem: ""
    readonly property string output: Phone.screen ? Phone.screen.name : ""
    readonly property bool due: SettingsService._loaded && root.output !== "" && Phone.portrait
    readonly property real wanted: SettingsService.appScale
    readonly property bool calm: PowerProfileService.current === "power-saver"
    property string _set: ""
    readonly property string _all: root.wanted + (root.calm ? " calm" : " quick")
    onDueChanged: root._apply()
    on_AllChanged: root._apply()
    // The panel starts at the rate its driver likes best, not at its highest. A
    // mode is asked for only where it is another one: setting it can blank it.
    readonly property string _script: `
        rate=$(wlr-randr | awk -v out="$1" -v calm="$3" '
            /^[^ ]/ { mine = $1 == out }
            mine && / px, .* Hz/ {
                hz = $3 + 0; n++; size[n] = $1; at[n] = hz; text[n] = $3
                if (/current/) now = n
            }
            END {
                if (!now) exit
                best = now
                for (i = 1; i <= n; i++)
                    if (size[i] == size[now] && at[i] >= 59 && (calm ? at[i] < at[best] : at[i] > at[best])) best = i
                if (best != now) print size[best] "@" text[best] "Hz"
            }')
        exec wlr-randr --output "$1" --scale "$2" $\{rate:+--mode "$rate"}`
    function _apply() {
        if (!root.due || root._set === root._all || _proc.running) return
        _proc.asked = root._all
        _proc.command = ["sh", "-c", root._script, "sh", root.output, String(root.wanted), root.calm ? "1" : "0"]
        _proc.running = true
    }
    readonly property Process _proc: Process {
        property string asked: ""
        onExited: code => {
            root._set = asked
            root.problem = code === 0 ? "" : "The size did not change"
            if (code !== 0) console.warn("rime-mobile: wlr-randr --scale " + asked + " ended with " + code)
            root._apply()          // chosen again meanwhile
        }
    }
}
