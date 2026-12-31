import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import "../"
import "../../"
import "../icons.js" as Icons
import "art.js" as Art

// One direction of sound (`key`: "output" or "input"): how loud, and through
// which device.
PanelPage {
    id: root
    readonly property bool mic: root.key === "input"
    readonly property var  node: root.mic ? Pipewire.defaultAudioSource : Pipewire.defaultAudioSink
    readonly property bool there: root.node !== null && root.node.ready && root.node.audio !== null
    readonly property var  devices: Pipewire.nodes.values.filter(n => n.audio !== null && !n.isStream && n.isSink === !root.mic)
    function nameOf(n) { return n.nickname || n.description || n.name || "Unknown" }
    PwObjectTracker { objects: root.shown ? root.devices.concat(root.node ? [root.node] : []) : [] }

    BarPart {
        width: root.contentWidth; height: root.theme.px(32)
        BarSlider {
            width: parent.width
            label: root.mic ? "Microphone" : "Volume"
            active: root.there; mutable: root.there
            muted: root.there && root.node.audio.muted
            value: root.there ? root.node.audio.volume : 0
            icon: root.mic ? "mic" : ""
            art: root.mic ? (muted ? { s: Icons.icon("mic").s + "M4 3l16 18" } : Icons.icon("mic")) : Icons.volume(value > 0.5 ? 2 : value > 0 ? 1 : 0, muted)
            onMoved: v => { if (root.there) { root.node.audio.volume = v; if (root.node.audio.muted && v > 0) root.node.audio.muted = false } }
            onMuteToggled: if (root.there) root.node.audio.muted = !root.node.audio.muted
        }
    }
    PanelNote {
        width: root.contentWidth; big: true
        visible: root.devices.length === 0
        text: root.mic ? "No microphone found" : "No sound output found"
    }
    PanelList {
        id: list
        visible: root.devices.length > 0
        width: root.contentWidth
        most: Math.min(root.theme.px(360), root.room - root.theme.px(80))
        Accessible.role: Accessible.List
        Accessible.name: root.mic ? "Input devices" : "Output devices"
        Repeater {
            model: ScriptModel { values: root.devices }
            PanelRow {
                id: row
                required property var modelData
                readonly property bool phones: /head|buds|ear|airpod|wf-|wh-/i.test(row.label)
                readonly property bool monitor: /hdmi|displayport|monitor/i.test(row.label)
                width: list.width
                label: row.modelData ? root.nameOf(row.modelData) : ""
                on: root.node !== null && row.modelData === root.node
                icon: root.mic ? "mic" : "headphones"
                art: root.mic || row.phones ? null : row.monitor ? Icons.icon("screen") : Art.ART.speaker
                spoken: row.label + (row.on ? ", in use" : "")
                onActivated: if (root.mic) Pipewire.preferredDefaultAudioSource = row.modelData; else Pipewire.preferredDefaultAudioSink = row.modelData
                tail: BarIcon { visible: row.on; anchors.verticalCenter: parent.verticalCenter; name: "check"; size: root.theme.px(18); color: Theme.accentText }
            }
        }
    }
}
