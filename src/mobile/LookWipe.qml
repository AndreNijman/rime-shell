import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../"
import "../services"

// From dark to light, or back: the old look lies over everything as a picture
// and is wiped off from the bottom edge up. It takes a moment until the new
// colours are worked out, and the picture stands for the screen until then.
PanelWindow {
    id: root
    readonly property string dir: (Quickshell.env("XDG_RUNTIME_DIR") || "") + "/rime-shell"
    readonly property string file: root.dir + "/look.ppm"
    property bool wanted: false
    property bool dark: false           // as it was
    property real left: 1               // of the picture

    screen: Phone.screen
    visible: Phone.here && root.wanted && picture.status === Image.Ready
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    surfaceFormat.opaque: false
    WlrLayershell.namespace: "rime-mobile-wipe"
    WlrLayershell.layer: WlrLayer.Overlay
    mask: Region { item: none }
    Item { id: none }

    function done() {
        wipe.stop(); late.stop()
        root.wanted = false
        picture.source = ""
        Quickshell.execDetached(["rm", "-f", "--", root.file])
    }
    Connections {
        target: WallpaperService
        function onModeChanged() {
            if (root.wanted || take.running || LockState.locked || IdleDimService.idleState === "off" || !(Motion.softWipe > 0)
                    || WallpaperService.mode === (PhoneLook.dark ? "dark" : "light") || !Quickshell.env("XDG_RUNTIME_DIR")) return
            root.dark = PhoneLook.dark
            root.left = 1
            root.wanted = true
            take.running = true
            late.restart()
        }
    }
    Connections {
        target: PhoneLook
        function onDarkChanged() { if (root.wanted) { if (root.visible) settle.restart(); else root.done() } }
    }
    Connections { target: LockState; function onLockedChanged() { if (LockState.locked && root.wanted) root.done() } }
    Process {
        id: take
        command: ["sh", "-c", 'umask 077 && mkdir -p -- "$1" && exec grim -g "$2" -t ppm "$3"', "sh", root.dir,
                  Phone.screen ? Phone.screen.x + "," + Phone.screen.y + " " + Phone.width + "x" + Phone.height : "", root.file]
        // The colours may have been quicker: it would be a picture of the new ones.
        onExited: code => { if (code === 0 && root.wanted && PhoneLook.dark === root.dark) picture.source = "file://" + root.file; else root.done() }
    }
    // The new pictures are read meanwhile.
    Timer { id: settle; interval: 120; onTriggered: wipe.start() }
    Timer { id: late; interval: 4000; onTriggered: if (!wipe.running) root.done() }
    NumberAnimation {
        id: wipe
        target: root; property: "left"; from: 1; to: 0; duration: Motion.softWipe
        easing.type: Easing.BezierSpline; easing.bezierCurve: [0.4, 0.1, 0.1, 1, 1, 1]
        onFinished: root.done()
    }
    Item {
        width: parent.width; height: Math.ceil(parent.height * root.left)
        clip: true
        Image { id: picture; width: root.width; height: root.height; cache: false }
    }
}
