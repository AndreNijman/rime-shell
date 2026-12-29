import QtQuick
import Quickshell
import Quickshell.Io

// The finger that comes in from the side of the phone, as the shell sees it
// (src/mobile/BackPull.qml). Without the shell, or with one that has started
// again since, the side swipe is still Alt+Left when it ends.
Item {
    id: root
    property string appId: ""
    property int deep: 0            // pages that can go back
    signal at(real part)
    signal end(bool go, real speed)

    function _say() { if (line.connected) { line.write(root.appId + " " + root.deep + "\n"); line.flush() } }
    // A page opens: the moment to look for the shell, and look again.
    onDeepChanged: if (line.connected) root._say(); else if (root.deep > 0 && root.appId !== "") { line.connected = false; line.connected = true }
    Socket {
        id: line
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/rime-shell/back.sock"
        onConnectionStateChanged: root._say()
        parser: SplitParser {
            onRead: said => {
                const w = said.split(" ")
                if (w[0] === "at") root.at(Number(w[1]) || 0)
                else if (w[0] === "end") root.end(w[1] === "1", Number(w[2]) || 0)
            }
        }
    }
}
