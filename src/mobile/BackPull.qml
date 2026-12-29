pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../"

// What an app of Rime's own says about its pages.
//
// That it has a page open over another. That page goes back under the finger:
// while one comes in from the side the app is told where it is, and at the end
// whether that was a way back. Every other app gets its key when the finger
// lifts (MobileState.back).
//
// And whether a picture is at the top of the page (Strips.plain).
//
// Settings is in this process and calls tell(). The others hold a connection to
// rime-shell/back.sock (apps/kit/SideSwipe.qml). They say "org.rimeos.Apps 2 0":
// two pages that can go back, no picture. They hear "at 0.31" and "end 1 2.4".
// It costs nothing while nobody swipes.
Singleton {
    id: root

    property var _deep: ({})        // app id: { at(part), end(go, speed) }
    property var _one: null         // who follows the finger that is down
    readonly property bool following: root._one !== null

    // `who` is null once the app is at its first page.
    function tell(app, who) {
        const now = Object.assign({}, root._deep)
        if (who) now[app] = who; else delete now[app]
        root._deep = now
    }

    // Only where back would be the app's: the shell's own things go first, and a
    // question over the app is a window of its own.
    function begin() {
        root._one = null
        if (Motion.reduced || MobileState.canGoBack || MobileState.view !== "app" || !MobileState.current) return
        const front = MobileState.frontWindow()
        root._one = front === MobileState.current ? root._deep[front.appId] ?? null : null
    }
    // part: how much of the screen's width the finger has come in.
    function at(part) { if (root._one) root._one.at(Math.max(0, Math.min(1, part))) }
    // speed: widths a second, inward. False: nobody followed, so it is the key's turn.
    function end(go, speed) {
        const one = root._one
        root._one = null
        if (one) one.end(go, speed)
        return one !== null
    }

    readonly property string _dir: Quickshell.env("XDG_RUNTIME_DIR") ? Quickshell.env("XDG_RUNTIME_DIR") + "/rime-shell" : ""
    Component.onCompleted: if (root._dir !== "") make.running = true
    // The folder first. A socket left by a shell that crashed would be in the way.
    Process {
        id: make
        command: ["sh", "-c", 'umask 077 && mkdir -p -- "$1" && rm -f -- "$1/back.sock"', "sh", root._dir]
        onExited: code => server.active = code === 0
    }
    SocketServer {
        id: server
        path: root._dir + "/back.sock"
        handler: Socket {
            id: line
            property string app: ""
            readonly property var who: ({
                at: part => { line.write("at " + part.toFixed(4) + "\n"); line.flush() },
                end: (go, speed) => { line.write("end " + (go ? 1 : 0) + " " + speed.toFixed(3) + "\n"); line.flush() }
            })
            // At its first page, or not there any more.
            function gone() {
                if (line.app === "" || root._deep[line.app] !== line.who) return
                if (root._one === line.who) root._one = null
                root.tell(line.app, null)
            }
            parser: SplitParser {
                onRead: said => {
                    const m = /^([A-Za-z0-9._-]{1,100}) (\d{1,3}) ([01])$/.exec(said)
                    if (!m) return
                    line.app = m[1]
                    Strips.plain(line.app, m[3] === "0")
                    if (m[2] !== "0") root.tell(line.app, line.who); else line.gone()
                }
            }
            onConnectedChanged: if (!line.connected) line.gone()
        }
    }
}
