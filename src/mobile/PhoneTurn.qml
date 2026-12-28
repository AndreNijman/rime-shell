pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../"

// The screen on its side, for the app in front that asks for it (`rime-shell-mobile
// ipc call mobile turn landscape`). It is given back when that app is left, leaves
// full screen or goes, and before the phone locks, whether or not it says so.
Singleton {
    id: root
    property var _for: null             // the app that asked
    property bool _wasFull: false       // it has been full screen since
    readonly property bool turned: root._for !== null
    readonly property bool due: root.turned && MobileState.view === "app" && MobileState.current === root._for && !LockState.locked
    readonly property bool full: root.turned && root._for.fullscreen
    // Looked at once both have settled: giving it back changes what they are made of.
    onDueChanged: Qt.callLater(root._look)
    onFullChanged: Qt.callLater(root._look)
    onTurnedChanged: root._apply()
    readonly property Connections _lock: Connections { target: LockState; function onLockStarting() { root._back() } }

    function turn(way) {
        if (way === "portrait") { root._back(); return true }
        if (way !== "landscape" || MobileState.view !== "app" || !MobileState.current || LockState.locked) return false
        root._wasFull = MobileState.current.fullscreen
        root._for = MobileState.current
        return true
    }
    function _look() {
        if (!root.turned) return
        if (root.full) root._wasFull = true
        if (!root.due || (root._wasFull && !root.full)) root._back()
    }
    function _back() { root._for = null; root._wasFull = false }

    // 270 has the top of the phone at the left hand.
    property bool _set: false
    function _apply() {
        if (root._set === root.turned || _proc.running || !Phone.screen) return
        _proc.asked = root.turned
        _proc.command = ["wlr-randr", "--output", Phone.screen.name, "--transform", root.turned ? "270" : "normal"]
        _proc.running = true
    }
    readonly property Process _proc: Process {
        property bool asked: false
        onExited: code => {
            root._set = asked
            if (code !== 0) console.warn("rime-mobile: wlr-randr --transform ended with " + code)
            root._apply()          // asked otherwise meanwhile
        }
    }
}
