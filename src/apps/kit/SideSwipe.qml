import QtQuick
import Quickshell
import Quickshell.Io

// What the phone's shell and an app's pages tell each other (src/mobile/BackPull.qml):
// the finger that comes in from the side, and what is at the top of the page. Without the shell, or with one that has started
// again since, the side swipe is still Alt+Left when it ends.
Item {
    id: root
    property string appId: ""
    property int deep: 0            // pages that can go back
    property bool picture: false    // at the top of the page, under the clock
    signal at(real part)
    signal end(bool go, real speed)

    function _say() { if (line.connected) { line.write(root.appId + " " + root.deep + " " + (root.picture ? 1 : 0) + "\n"); line.flush() } }
    function _look() { if (root.appId !== "") { line.connected = false; line.connected = true } }
    Component.onCompleted: root._look()
    onPictureChanged: root._say()
    // A page opens: also the moment to look for a shell that was not there.
    onDeepChanged: if (line.connected) root._say(); else if (root.deep > 0) root._look()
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
