import QtQuick
import Quickshell
import Quickshell.Io
import "../../mobile"

// The flash, and the light for films. Photos are made of several frames, so it
// stays lit for all of them, and light, colour and focus settle under it first.
// Behind it is the kernel's torch, where there is one; in front the screen.
Item {
    id: root
    required property var camera
    property bool film: false
    property string flash: "off"                    // or "auto", "on"
    property bool light: false                      // for a film
    readonly property bool has: root.camera.front ? !root.film : Torch.available
    readonly property bool helps: root.has && (root.film || root.camera.mode === "photo" || root.camera.mode === "pro")
    readonly property bool busy: root._step !== ""
    readonly property bool glow: root.busy && root.camera.front
    property string _step: ""                       // "settling", then "taking"

    function shoot() {
        if (root.busy) return
        if (!root.helps || root.film || root.flash === "off" || (root.flash === "auto" && !root.camera.now.dark)) { root.camera.shoot(); return }
        root._step = "settling"; _least.restart(); _most.restart()
    }
    function _take() { if (root._step !== "settling") return; _most.stop(); root._step = "taking"; root.camera.shoot(); _end.restart() }
    onHelpsChanged: { root.light = false; root._step = "" }
    Connections { target: root.camera; function onChanged() { if (root._step === "settling" && !_least.running && root.camera.now.settled) root._take() } }
    // The last frame has been taken once there is no more progress.
    readonly property bool _going: root.camera.progress >= 0
    on_GoingChanged: if (!root._going && root._step === "taking") root._step = ""
    Timer { id: _least; interval: 700 }
    Timer { id: _most; interval: 1800; onTriggered: root._take() }
    Timer { id: _end; interval: 500; onTriggered: if (!root._going) root._step = "" }

    // A light that is put back when its input ends, which it does with the app too, however that ends. So it is never
    // stopped, which would leave it lit: only its input is closed.
    component Lit: Process {
        property bool wanted: false
        onWantedChanged: if (!wanted) stdinEnabled = false; else if (!running) { stdinEnabled = true; running = true }
        onExited: if (wanted) { stdinEnabled = true; running = true }
    }
    Lit {
        wanted: (root.light && root.film || root.busy) && !root.camera.front && Torch.available
        command: ["sh", "-c", 'n=$1; shift; for d; do brightnessctl -q -c leds -d "$d" set "$n"; done; cat >/dev/null; for d; do brightnessctl -q -c leds -d "$d" set 0; done', "sh", root.film ? "50%" : "100%"].concat(Torch.leds)
    }
    Lit {
        wanted: root.glow
        command: ["sh", "-c", 'n=$(brightnessctl -c backlight get) || exit; brightnessctl -q -c backlight set 100%; cat >/dev/null; brightnessctl -q -c backlight set "$n"']
    }
}
