pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../"
import "../services"

// The size of everything in apps (Settings → Display): the compositor's scale
// on the phone's own panel. The three sizes offered land 1080x2400 on whole
// pixels. The shell sizes itself from the width, so it looks the same at each.
Singleton {
    id: root
    property string problem: ""
    readonly property string output: Phone.screen ? Phone.screen.name : ""
    readonly property bool due: SettingsService._loaded && root.output !== "" && Phone.portrait
    readonly property real wanted: SettingsService.appScale
    property real _set: 0
    onDueChanged: root._apply()
    onWantedChanged: root._apply()
    function _apply() {
        if (!root.due || root._set === root.wanted || _proc.running) return
        _proc.asked = root.wanted
        _proc.command = ["wlr-randr", "--output", root.output, "--scale", String(root.wanted)]
        _proc.running = true
    }
    readonly property Process _proc: Process {
        property real asked: 0
        onExited: code => {
            root._set = asked
            root.problem = code === 0 ? "" : "The size did not change"
            if (code !== 0) console.warn("rime-mobile: wlr-randr --scale " + asked + " ended with " + code)
            root._apply()          // chosen again meanwhile
        }
    }
}
