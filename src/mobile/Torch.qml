pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The camera's light: the LEDs the kernel calls a torch, all of them together.
// logind lets the person at the screen write them (brightnessctl asks it).
Singleton {
    id: root
    // For tests only: a stand-in for /sys/class/leds.
    readonly property string _dir: Quickshell.env("RIME_LEDS_DIR") || "/sys/class/leds"
    property var _leds: []
    readonly property var leds: root._leds
    readonly property bool available: root._leds.length > 0
    property bool on: false
    function toggle() { if (root.available && !_write.running) { _write.wanted = !root.on; _write.running = true } }

    Process {
        running: true
        command: ["sh", "-c", 'for d in "$1"/*torch*; do [ -r "$d/max_brightness" ] && echo "${d##*/} $(cat "$d/brightness")"; done', "sh", root._dir]
        stdout: StdioCollector {
            onStreamFinished: {
                const found = text.trim().split("\n").filter(l => l !== "").map(l => l.split(" "))
                root._leds = found.map(l => l[0])
                root.on = found.some(l => Number(l[1]) > 0)
            }
        }
    }
    Process {
        id: _write
        property bool wanted: false
        // Half: bright, and the LED stays cool.
        command: ["sh", "-c", 'n=$1; shift; for d; do brightnessctl -q -c leds -d "$d" set "$n" || exit; done', "sh", _write.wanted ? "50%" : "0"].concat(root._leds)
        onExited: code => {
            if (code === 0) root.on = _write.wanted
            else MobileState.say("The torch did not switch")
        }
    }
}
