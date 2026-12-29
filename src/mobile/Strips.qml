pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../"
import "strips.js" as Edge

// ─────────────────────────────────────────────────────────────────────────────
// Strips — the colours of the two strips over and under an app: the app's own at
// that edge, so it reaches the ends of the screen.
//
// Read once as an app comes to rest in front, and again when it changes its
// title (a browser, on another page) or says it is at another kind of page
// (BackPull.qml). Never on a clock: an app that is simply
// there costs nothing. One row of pixels each, reduced to a colour at once.
// ─────────────────────────────────────────────────────────────────────────────
Singleton {
    id: root

    property var _seen: ({})        // app id: { top, bottom }, "" where it has no one colour
    readonly property var _of: MobileState.current ? root._seen[MobileState.current.appId] : undefined
    // Of an app that says it: whether the page it is at has only the page's own
    // colour at the top. Then nothing is read and the strip changes with the page.
    property var _plain: ({})
    function plain(app, is) {
        if (root._plain[app] === is) return
        root._plain = Object.assign({}, root._plain, { [app]: is })
        if (!is && root._still) _soon.restart()
    }
    function _top(app, c) { return !root._plain[app] && c && c.top ? c.top : PhoneLook.page }
    readonly property color top:    MobileState.current ? root._top(MobileState.current.appId, root._of) : PhoneLook.page
    readonly property color bottom: root._of && root._of.bottom ? root._of.bottom : PhoneLook.page
    // For a card, which may not be the app in front.
    function of(app) { const c = app ? root._seen[app.appId] : undefined; return { top: app ? root._top(app.appId, c) : PhoneLook.page, bottom: c && (c.bottom || c.top) || PhoneLook.page } }
    readonly property color topInk:    root.inkOn(root.top)
    readonly property color bottomInk: root.inkOn(root.bottom)
    function inkOn(c) {
        const dark = Theme.textPrimary.hslLightness < 0.5
        return Edge.light(c.r, c.g, c.b) === dark ? Theme.textPrimary : Theme.background
    }

    readonly property bool _still: MobileState.view === "app" && !MobileState.stageUp && !MobileState.film
                                   && !LockState.locked && Phone.settled && MobileState.current !== null
    on_StillChanged: if (root._still) _soon.restart(); else _soon.stop()
    Connections {
        target: MobileState.current
        ignoreUnknownSignals: true
        function onTitleChanged() { if (root._still) _soon.restart() }
    }
    // The keyboard lay over its foot; the app has it back now.
    Connections { target: OskService; function onDrawnChanged() { if (!OskService.drawn && root._still) _soon.restart() } }
    // The app may still be drawing itself.
    Timer { id: _soon; interval: 250; onTriggered: root._read() }
    function _read() {
        if (!root._still || read.running) return
        read.app = MobileState.current.appId
        read.foot = !OskService.drawn
        const row = y => Phone.screen.x + "," + (Phone.screen.y + y) + " " + Phone.width + "x1"
        read.command = ["sh", "-c", 'for at in "$2" "$3"; do grim -s 1 -g "$at" -t ppm - | tail -c "$1" | od -An -v -tu1 | tr "\\n" " "; echo; done', "sh",
                        String(Phone.width * 3), row(Phone.statusHeight + 2), row(Phone.height - Phone.navHeight - Phone.navFade - 2)]
        read.running = true
    }
    Process {
        id: read
        property string app: ""
        property bool foot: true
        stdout: StdioCollector {
            onStreamFinished: {
                // Something came over it meanwhile.
                if (!root._still || MobileState.current.appId !== read.app) return
                const rows = text.split("\n"), was = root._seen[read.app], now = Object.assign({}, root._seen)
                now[read.app] = { top: root._plain[read.app] && was ? was.top : Edge.edge(rows[0]), bottom: read.foot ? Edge.edge(rows[1] ?? "") : was ? was.bottom : "" }
                root._seen = now
            }
        }
    }
}
