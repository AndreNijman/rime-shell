import QtQuick
import Quickshell
import Quickshell.Io
import "../../mobile"

// The flash, and the light for films. A flash comes and goes: light and focus get
// a moment under it, then a few frames are taken, and it is out with the last.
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
    function _take() { if (root._step !== "settling") return; _most.stop(); root._step = "taking"; root.camera.shoot(true); _end.restart() }
    onHelpsChanged: { root.light = false; root._step = "" }
    Connections { target: root.camera; function onChanged() { if (root._step === "settling" && !_least.running && root.camera.now.settled) root._take() } }
    Connections { target: root.camera; function onCaught() { _end.stop(); if (root._step === "taking") root._step = "" } }
    Timer { id: _least; interval: 350 }
    Timer { id: _most; interval: 900; onTriggered: root._take() }
    Timer { id: _end; interval: 1500 + 3 * root.camera.now.shutter / 1000; onTriggered: root._step = "" }      // no picture came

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
