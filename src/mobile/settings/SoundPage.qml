import QtQuick
import Quickshell.Services.Pipewire
import "../"
import "../../"

Column {
    id: root
    readonly property var devices: Pipewire.nodes.values.filter(n => n.audio && !n.isStream)
    readonly property var outs: root.devices.filter(n => n.isSink)
    readonly property var ins: root.devices.filter(n => !n.isSink)
    readonly property var mic: Pipewire.defaultAudioSource
    readonly property bool micReady: root.mic !== null && root.mic.ready && root.mic.audio !== null
    function called(n) { return n.description || n.nickname || n.name }
    PwObjectTracker { objects: root.mic ? [root.mic] : [] }

    SetGroup {
        SetSlider {
            visible: MobileVolume.ready
            label: "Volume"; glyph: MobileVolume.glyph; says: MobileVolume.muted ? "Muted" : Math.round(value * 100) + "%"
            value: MobileVolume.value
            onMoved: v => MobileVolume.set(v)
            onGlyphTapped: MobileVolume.toggleMute()
        }
        SetRow { visible: !MobileVolume.ready; tappable: false; glyph: "󰖁"; label: "Volume"; detail: "No speaker found" }
        SetSwitch {
            glyph: "󰂛"; label: "Do not disturb"; detail: "Notifications arrive quietly"
            on: ShellState.dnd
            onToggled: ShellState.dnd = !ShellState.dnd
        }
    }
    SetGroup {
        title: "Play sound through"; visible: root.outs.length > 0
        Repeater {
            model: root.outs
            SetRow {
                required property var modelData
                readonly property bool used: modelData === Pipewire.defaultAudioSink
                glyph: used ? "󰄬" : "󰓃"; strong: used; label: root.called(modelData)
                onTapped: Pipewire.preferredDefaultAudioSink = modelData
            }
        }
    }
    SetGroup {
        title: "Microphone"
        SetSlider {
            visible: root.micReady
            label: "Level"; glyph: root.micReady && root.mic.audio.muted ? "󰍭" : "󰍬"
            says: root.micReady && root.mic.audio.muted ? "Muted" : Math.round(value * 100) + "%"
            value: root.micReady ? root.mic.audio.volume : 0
            onMoved: v => { root.mic.audio.muted = false; root.mic.audio.volume = v }
            onGlyphTapped: root.mic.audio.muted = !root.mic.audio.muted
        }
        Repeater {
            model: root.ins
            SetRow {
                required property var modelData
                readonly property bool used: modelData === root.mic
                glyph: used ? "󰄬" : "󰍬"; strong: used; label: root.called(modelData)
                onTapped: Pipewire.preferredDefaultAudioSource = modelData
            }
        }
        SetNote { visible: root.ins.length === 0; text: "No microphone found." }
    }
}
