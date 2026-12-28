pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../services"

// ─────────────────────────────────────────────────────────────────────────────
// Haptics — what a finger feels: a short tick where something under it took.
//
// It says "that was enough" (a swipe that would go back now, a hold that was
// recognised), never "look here". The motor is reached by
// src/scripts/rime-haptics.py, which plays nothing longer than a tick; a phone
// without one, or with this turned off, runs nothing.
// ─────────────────────────────────────────────────────────────────────────────
Singleton {
    id: root

    property bool present: false        // there is a motor
    property bool ready: false          // and it can be played
    readonly property real strength: ({ light: 0.5, medium: 1, strong: 1.8 })[SettingsService.haptics] ?? 0

    // [ms, percent, then for each more: pause, ms, percent], at medium strength.
    readonly property var feels: ({
        key:   [8, 30],                 // a key, a digit
        tick:  [10, 40],                // a step: the next letter, a switch, another app
        click: [16, 55],                // it is enough: back, the switcher, a hold
        wrong: [30, 50, 70, 30, 50]     // twice: not that PIN
    })
    function play(feel) {
        if (!root.ready || root.strength === 0) return
        if (feel === "key" && !SettingsService.keyHaptics) return
        root._send(root.feels[feel])
    }
    function _send(feel) {
        _proc.write(feel.map((n, i) => i % 3 === 1 ? Math.min(100, Math.round(n * root.strength)) : n).join(" ") + "\n")
    }

    // Felt as it is chosen, also when that is what starts the motor's helper.
    property bool _sample: false
    function sample() { if (root.ready) root.play("click"); else root._sample = true }

    // The motor's driver may come up after the shell, and may come back: tried
    // again a few times, each later than the last. Turned off, it is only asked
    // once whether there is a motor, for Settings.
    property int _tries: 0
    readonly property bool _wanted: root.strength > 0
    on_WantedChanged: { root._tries = 0; _again.stop(); _proc.running = root._wanted }
    Component.onCompleted: _proc.running = true
    Process {
        id: _proc
        stdinEnabled: true
        command: Quickshell.env("RIME_HAPTICS") ? [Quickshell.env("RIME_HAPTICS")]
                                                : ["python3", "-I", Quickshell.shellDir + "/src/scripts/rime-haptics.py"]
        stdout: SplitParser {
            onRead: line => {
                if (line !== "ready") return
                root.present = true
                if (!root._wanted) { _proc.running = false; return }
                root.ready = true
                if (root._sample) root.play("click")
                root._sample = false
            }
        }
        stderr: SplitParser { onRead: line => console.warn(line) }
        onExited: {
            root.ready = false
            if (root._tries < 5 && (root._wanted || !root.present)) _again.start()
        }
    }
    Timer {
        id: _again
        interval: 2000 * Math.pow(2, root._tries)
        onTriggered: { root._tries += 1; _proc.running = true }
    }
    // Five minutes up counts as healthy again.
    Timer { interval: 300000; running: root.ready; onTriggered: root._tries = 0 }
}
