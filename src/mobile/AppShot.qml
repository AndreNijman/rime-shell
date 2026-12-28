import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../"

// ─────────────────────────────────────────────────────────────────────────────
// AppShot — the picture of the app that is just being left.
//
// It is the screen that is copied, between the two strips, while the stage over
// it is still transparent; `taking` keeps it so until the copy is in. Two ways
// to it: a ScreencopyView, which is one frame on a GPU, and grim. Quickshell
// 0.3.2 never starts a ScreencopyView where the compositor has no render device
// (a virtual machine without one), so until the first one has delivered, grim
// is asked at the same time and whichever is in first is used. With neither in
// `patience`, the card shows the app's icon.
// ─────────────────────────────────────────────────────────────────────────────
Item {
    id: root

    property var app: null
    property var early: null        // the app this finger has the picture of already
    readonly property bool taking: root.app !== null
    readonly property int patience: 250
    // What a card shows at rest.
    readonly property real detail: 0.7
    // Not the keyboard: it stays behind, and the card is the app's.
    property rect area

    Connections {
        target: MobileState
        function onLeaving() { root.take() }      // by a button, with no finger on its way
        // From the moment the pill is touched: by the time the finger has moved
        // enough to mean something, the picture is there and moves with it.
        function onTouchingChanged() {
            if (!MobileState.touching) root.early = null
            else if (MobileState.view === "app" && MobileState.launching === null) { root.take(); if (root.taking) root.early = root.app }
        }
        function onGesturingChanged() {
            if (MobileState.gesturing && MobileState.view === "app" && root.early !== MobileState.current) root.take()
        }
    }
    function take() {
        if (root.taking || !MobileState.current || MobileState.shade > 0 || MobileState.sheet !== "") return
        root.area = Qt.rect(0, Phone.statusHeight, Phone.width, Phone.height - Phone.statusHeight - Phone.navHeight
                                                                - (OskService.open ? Math.round(OskService.height) : 0))
        root.app = MobileState.current
        patienceOver.restart()
        copy.captureSource = Phone.screen
        if (!root.direct) grim.take()
    }
    function done(url, drop) {
        const app = root.app
        root.app = null
        patienceOver.stop()
        copy.captureSource = null
        if (app !== null && url !== "") MobileState.keepShot({ top: app, url: url, drop: drop })
        else drop()
    }
    Timer { id: patienceOver; interval: root.patience; onTriggered: root.done("", () => {}) }

    // ── From the GPU ────────────────────────────────────────────────────────
    property bool direct: false
    Item {
        id: frame
        // In the scene, or nothing copies into it; the same pixels as the app
        // it lies on.
        visible: root.taking
        x: root.area.x; y: root.area.y; width: root.area.width; height: root.area.height
        clip: true
        ScreencopyView {
            id: copy
            y: -root.area.y
            width: Phone.width; height: Phone.height
            onHasContentChanged: {
                if (!hasContent || !root.taking) return
                root.direct = true
                const app = root.app
                // `result` holds the picture for as long as the function does.
                frame.grabToImage(result => { if (root.app === app) root.done(String(result.url), () => { result = null }) },
                                  Qt.size(Math.round(frame.width * root.detail), Math.round(frame.height * root.detail)))
            }
        }
    }

    // ── From grim ───────────────────────────────────────────────────────────
    // Into the runtime directory, which is memory and only this person's.
    readonly property string dir: (Quickshell.env("XDG_RUNTIME_DIR") || "") + "/rime-shell"
    Component.onCompleted: if (Quickshell.env("XDG_RUNTIME_DIR"))
        Quickshell.execDetached(["sh", "-c", 'rm -f -- "$1"/card-*.ppm', "sh", root.dir])
    Process {
        id: grim
        property int n: 0
        property string path: ""
        property var of: null
        function take() {
            if (running || !Quickshell.env("XDG_RUNTIME_DIR")) return
            n += 1
            of = root.app
            path = root.dir + "/card-" + n + ".ppm"
            const a = root.area
            command = ["sh", "-c", 'umask 077 && mkdir -p -- "$1" && exec grim -s "$2" -g "$3" -t ppm "$4"', "sh", root.dir,
                       String(root.detail), Phone.screen.x + "," + (Phone.screen.y + a.y) + " " + a.width + "x" + a.height, path]
            running = true
        }
        onExited: code => {
            const file = path
            const drop = () => Quickshell.execDetached(["rm", "-f", "--", file])
            if (code === 0 && root.taking && root.app === of) root.done("file://" + file, drop)
            else drop()
        }
    }
}
