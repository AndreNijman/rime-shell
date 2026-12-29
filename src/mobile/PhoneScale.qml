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
// finger's sake, and as seldom with the battery saver on. The launcher has set the
// highest already: Qt times animations by the rate it finds as it starts.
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
    // One made anew has the compositor's own size and rate.
    readonly property var _screen: Phone.screen
    on_ScreenChanged: { root._set = ""; root._apply() }
    on_AllChanged: root._apply()
    function _apply() {
        if (!root.due || root._set === root._all || _proc.running) return
        _proc.asked = root._all
        _proc.command = ["sh", Quickshell.shellPath("src/scripts/phone-panel.sh"), root.output, root.calm ? "calm" : "quick", String(root.wanted)]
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
