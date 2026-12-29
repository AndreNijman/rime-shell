import QtQuick
import "../"
import "../../"
import "../../apps/kit"
import "../../components"
import "../../services/earbuds/earbuds.js" as Buds

// Everything the connected earbuds let Linux set, or where they are when
// another computer of yours has them. A setting they do not have is not shown.
Column {
    id: root
    readonly property ThemeSet theme: Phone.theme
    readonly property var state: Earbuds.state
    readonly property bool usable: Earbuds.trouble === ""
    property bool more: false
    width: parent ? parent.width : 0
    readonly property string title: Earbuds.shown ? Earbuds.name : "Earbuds"
    readonly property bool worn: !Buds.notWorn(Earbuds.state)
    readonly property var range: Earbuds.state?.caps?.ambient_level ?? null

    component Switch: SetSwitch {
        property string setting: ""
        visible: Earbuds.has(setting)
        enabled: root.usable && !Earbuds.waiting(setting)
        on: Earbuds.value(setting) === true
        onToggled: Earbuds.set(setting, !on)
    }
    component Choice: SetChoice {
        property string setting: ""
        visible: Earbuds.has(setting)
        enabled: root.usable
        value: Earbuds.value(setting)
        onChosen: v => Earbuds.set(setting, v)
    }

    ServiceRef { service: Earbuds }

    SetNote { visible: !Earbuds.shown; text: "None connected. Take them out of the case near the phone, or pair them under Bluetooth." }
    SetLevels { visible: Earbuds.connected && levels.length > 0; levels: Buds.batteries(root.state).map(b => ({ value: b.level, word: b.part + (b.charging ? ", charging" : ""), low: b.low })) }
    SetNote { readonly property string label: text; visible: !Earbuds.connected && text !== ""; text: Earbuds.moving ? "Connecting" : Earbuds.elsewhere }
    SetNote { wrong: true; text: (Earbuds.connected ? Earbuds.trouble : "") || Earbuds.problem }
    PillButton {
        visible: Earbuds.shown && !Earbuds.connected
        enabled: !Earbuds.moving; strong: true
        label: "Use here"
        onTapped: Earbuds.useHere()
    }
    PillButton {
        visible: Earbuds.connected && Earbuds.trouble !== ""
        label: root.state?.disabled ? "Turn on" : "Try again"
        onTapped: Earbuds.retry()
    }

    SetGroup {
        title: "Listening"
        visible: Earbuds.connected && Earbuds.has("noise")
        SetChoice {
            name: "Noise control"; enabled: root.usable && root.worn
            detail: root.usable && !root.worn ? "Put one in to change it" : ""
            value: Earbuds.value("noise") ?? ""
            options: [{ value: "nc", label: "Cancel noise" }, { value: "ambient", label: "Ambient" }, { value: "off", label: "Off" }]
            onChosen: v => { if (enabled) Earbuds.set("noise", v) }
        }
        Column {
            width: parent.width
            visible: Earbuds.value("noise") === "ambient"
            SetSlider {
                id: level
                visible: root.range !== null && Earbuds.value("auto-ambient") !== true
                enabled: root.usable && root.worn
                label: "Ambient level"; sign: "vol"
                says: visible ? Buds.barToLevel(shown, root.range) : ""
                value: visible ? Buds.levelToBar(Earbuds.value("ambient-level") ?? root.range[0], root.range) : 0
                // Not one change for every pixel: where the finger rests.
                property int put: -1
                onMoved: v => { put = Buds.barToLevel(v, root.range); rest.restart() }
                Timer { id: rest; interval: 150; onTriggered: if (level.put !== Earbuds.value("ambient-level")) Earbuds.set("ambient-level", level.put) }
            }
            Switch { setting: "auto-ambient"; label: "Adjust by itself"; detail: "Louder where it is loud" }
            Switch { setting: "focus-on-voice"; label: "Focus on voices" }
        }
        Switch { setting: "speak-to-chat"; label: "Speak-to-Chat"; detail: "Music pauses while you talk" }
        SetRow {
            visible: Earbuds.connected
            label: root.more ? "Fewer earbud settings" : "More earbud settings"
            detail: root.more ? "" : "Equaliser, devices, touch, power"
            onTapped: root.more = !root.more
            LineSign { name: root.more ? "up" : "down"; ink: PhoneLook.pageSecond; width: root.theme.px(20); height: width }
        }
    }
    SetGroup {
        visible: Earbuds.device !== null
        SetRow { label: "Disconnect"; onTapped: Earbuds.device.disconnect() }
    }

    Column {
        width: parent.width
        visible: root.more && Earbuds.connected
        SetGroup {
            apart: true
            title: "Sound"
            visible: Earbuds.has("equaliser") || Earbuds.has("dsee") || Earbuds.has("connection-mode")
            Choice { setting: "equaliser"; visible: options.length > 0; label: "Equaliser"; options: Buds.presets(root.state) }
            EqBars {
                visible: Buds.editable(Earbuds.value("equaliser")) && Earbuds.has("equaliser-bands")
                enabled: root.usable
                gains: Earbuds.value("equaliser-bands") ?? []
                onPicked: g => Earbuds.set("equaliser-bands", g)
            }
            Switch { setting: "dsee"; label: "DSEE Extreme"; detail: "Fills in what compression took out" }
            Choice {
                setting: "connection-mode"; label: "Bluetooth connection"
                detail: root.state?.codec ? "Playing in " + root.state.codec + ". A change reconnects the earbuds." : "A change reconnects the earbuds."
                options: [{ value: "quality", label: "Quality" }, { value: "stable", label: "Stable" }, { value: "low-latency", label: "Low delay" }]
            }
        }
        SetGroup {
            apart: true
            title: "Devices"
            visible: Earbuds.has("multipoint") || (root.state?.devices ?? []).length > 0
            Switch { setting: "multipoint"; label: "Two devices at once"; detail: "A change reconnects the earbuds" }
            Repeater {
                model: root.state?.devices ?? []
                SetRow {
                    required property var modelData
                    readonly property string setting: modelData.connected ? "play-from" : "connect-device"
                    enabled: root.usable && !Earbuds.waiting(setting)
                    tappable: !modelData.playing
                    strong: modelData.playing
                    label: modelData.name; detail: Buds.deviceDetail(modelData)
                    onTapped: Earbuds.set(setting, modelData.address)
                }
            }
        }
        SetGroup {
            apart: true
            title: "Touch and wearing"
            Choice { setting: "touch-left"; label: "Taps on the left"; options: root.taps }
            Choice { setting: "touch-right"; label: "Taps on the right"; options: root.taps }
            Switch { setting: "pause-when-removed"; label: "Pause when one is taken out" }
            Switch { setting: "one-bud-noise"; label: "Noise cancelling with one earbud" }
            Choice {
                setting: "speak-to-chat-sensitivity"; label: "Speak-to-Chat hears"
                options: [{ value: "auto", label: "Automatic" }, { value: "high", label: "Quiet talk" }, { value: "low", label: "Loud talk" }]
            }
            Choice {
                setting: "speak-to-chat-timeout"; label: "Speak-to-Chat ends"
                options: [{ value: "short", label: "Soon" }, { value: "standard", label: "After a while" }, { value: "long", label: "Late" }, { value: "never", label: "By hand" }]
            }
        }
        SetGroup {
            apart: true
            title: "Calls and voice"
            visible: Earbuds.has("sidetone") || Earbuds.has("voice-volume")
            Switch { setting: "sidetone"; label: "Hear your own voice in calls" }
            Choice { setting: "voice-volume"; label: "Voice guidance volume"; options: [-2, -1, 0, 1, 2].map(v => ({ value: v, label: Buds.gain(v) })) }
        }
        SetGroup {
            apart: true
            title: "Power"
            Choice {
                setting: "auto-power-off"; label: "Turn off by themselves"
                options: [{ value: "when-removed", label: "When taken out" }, { value: "5-min", label: "5 minutes" }, { value: "15-min", label: "15 minutes" },
                          { value: "30-min", label: "30 minutes" }, { value: "1-hour", label: "1 hour" }, { value: "3-hours", label: "3 hours" }, { value: "never", label: "Never" }]
            }
            SetNote { text: root.state?.firmware ? "Firmware " + root.state.firmware + ". Updates come from Sony's app on an Android phone or iPhone." : "" }
        }
    }
    readonly property var taps: [{ value: "playback", label: "Play and skip" }, { value: "noise", label: "Noise control" }, { value: "none", label: "Nothing" }]
}
