import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import "../../../"
import "../../../components"
import "../../../components/config"

// Sound: the output, the microphone and each app's volume. The new look's page
// (SettingsLook); the bar's sound panel has the same devices in less room.
//
// PipeWire says all of it and takes every change at once, so nothing here is
// stored by the Shell.
CfgScroll {
    id: root

    lifecycle: "live"
    // Volumes and names are only read while somebody looks (PwObjectTracker).
    property bool onScreen: false

    readonly property var sink:   Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    readonly property var _nodes: root.onScreen ? Pipewire.nodes.values.filter(n => n.audio !== null) : []
    readonly property var sinks:   root._nodes.filter(n => !n.isStream && n.isSink)
    readonly property var sources: root._nodes.filter(n => !n.isStream && !n.isSink)
    readonly property var streams: root._nodes.filter(n => n.isStream && n.isSink)

    PwObjectTracker { objects: root._nodes }

    function deviceName(n) { return n ? n.nickname || n.description || n.name || "Unknown device" : "" }
    function appName(n) {
        const p = n.properties || {}
        return p["application.name"] || n.description || n.name || "Unknown app"
    }
    function _choices(list) { return list.map(n => ({ value: n.id, label: root.deviceName(n) })) }

    CfgSection {
        title: "Output"
        first: true
        CfgRow {
            shown: !root.sink
            art: "vol"
            label: "No output"
            description: "No speakers or headphones are connected."
        }
        CfgRow {
            shown: !!root.sink
            label: "Volume"
            plainText: true
            description: !root.sink || !root.sink.audio ? "" : root.sink.audio.muted ? "Muted" : root.deviceName(root.sink)
            CfgSlider {
                from: 0; to: 100; suffix: "%"
                value: root.sink && root.sink.audio && !root.sink.audio.muted ? Math.round(root.sink.audio.volume * 100) : 0
                onMoved: function (v) {
                    if (!root.sink || !root.sink.audio) return
                    root.sink.audio.muted = false
                    root.sink.audio.volume = v / 100
                }
            }
        }
        CfgRow {
            shown: !!root.sink
            label: "Mute"
            CfgSwitch {
                checked: !!(root.sink && root.sink.audio && root.sink.audio.muted)
                onToggled: function (v) { if (root.sink && root.sink.audio) root.sink.audio.muted = v }
            }
        }
        CfgRow {
            shown: root.sinks.length > 1
            label: "Play through"
            CfgSegmented {
                options: root._choices(root.sinks)
                value: root.sink ? root.sink.id : -1
                onSelected: function (id) { Pipewire.preferredDefaultAudioSink = root.sinks.find(n => n.id === id) || null }
            }
        }
    }

    CfgSection {
        title: "Microphone"
        CfgRow {
            shown: !root.source
            art: "mic"
            label: "No microphone"
            description: "No microphone is connected."
        }
        CfgRow {
            shown: !!root.source
            label: "Level"
            plainText: true
            description: !root.source || !root.source.audio ? "" : root.source.audio.muted ? "Muted" : root.deviceName(root.source)
            CfgSlider {
                from: 0; to: 100; suffix: "%"
                value: root.source && root.source.audio && !root.source.audio.muted ? Math.round(root.source.audio.volume * 100) : 0
                onMoved: function (v) {
                    if (!root.source || !root.source.audio) return
                    root.source.audio.muted = false
                    root.source.audio.volume = v / 100
                }
            }
        }
        CfgRow {
            shown: !!root.source
            label: "Mute the microphone"
            CfgSwitch {
                checked: !!(root.source && root.source.audio && root.source.audio.muted)
                onToggled: function (v) { if (root.source && root.source.audio) root.source.audio.muted = v }
            }
        }
        CfgRow {
            shown: root.sources.length > 1
            label: "Listen with"
            CfgSegmented {
                options: root._choices(root.sources)
                value: root.source ? root.source.id : -1
                onSelected: function (id) { Pipewire.preferredDefaultAudioSource = root.sources.find(n => n.id === id) || null }
            }
        }
    }

    CfgSection {
        title: "Apps"
        CfgRow {
            shown: root.streams.length === 0
            art: "music"
            label: "Nothing is playing"
            description: "An app shows up here while it plays sound."
        }
        Repeater {
            model: root.streams
            delegate: CfgRow {
                id: app
                required property var modelData
                label: root.appName(app.modelData)
                plainText: true
                description: (app.modelData.properties || {})["media.name"] || ""
                art: "music"
                CfgSlider {
                    from: 0; to: 100; suffix: "%"
                    value: app.modelData.audio && !app.modelData.audio.muted ? Math.round(app.modelData.audio.volume * 100) : 0
                    onMoved: function (v) {
                        if (!app.modelData.audio) return
                        app.modelData.audio.muted = false
                        app.modelData.audio.volume = v / 100
                    }
                }
            }
        }
    }
}
