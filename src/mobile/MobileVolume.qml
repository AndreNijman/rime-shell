pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import "../"

// The speaker's volume, for the slider, the side keys and the bar they show.
Singleton {
    id: root
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property bool ready: root.sink !== null && root.sink.ready && root.sink.audio !== null
    readonly property real value: root.ready ? root.sink.audio.volume : 0
    readonly property bool muted: root.ready && root.sink.audio.muted
    readonly property string glyph: root.muted || root.value === 0 ? "󰖁" : root.value > 0.5 ? "󰕾" : "󰖀"
    // Where the sound comes out, and how it gets there: "WF-1000XM6, LDAC".
    readonly property string output: {
        if (!root.ready) return ""
        const codec = (root.sink.properties["api.bluez5.codec"] ?? "").replace(/_/g, " ").toUpperCase()
        return (root.sink.description || root.sink.nickname || "") + (codec ? ", " + codec : "")
    }
    property bool showing: false

    function set(v) {
        if (!root.ready) return
        root.sink.audio.muted = false
        root.sink.audio.volume = Math.max(0, Math.min(1, v))
    }
    function toggleMute() { if (root.ready) root.sink.audio.muted = !root.sink.audio.muted }
    function step(by) {
        root.set(Math.round((root.value + by) * 100) / 100)
        root.showing = true
        _hide.restart()
    }
    function stay() { _hide.restart() }
    readonly property Timer _hide: Timer { interval: 1800; onTriggered: root.showing = false }
    PwObjectTracker { objects: root.sink ? [root.sink] : [] }
}
