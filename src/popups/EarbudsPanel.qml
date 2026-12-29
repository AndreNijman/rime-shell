import QtQuick
import "../"
import "../services"
import "../services/earbuds/earbuds.js" as Buds
import "../components"
import "../components/config"

// Sony earbuds, above the Bluetooth tab's devices: their batteries, noise
// control and settings while they are connected here, or which computer of yours
// has them and "Use here". It takes no room when there is neither.
Column {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    property bool looking: true         // the tab is on screen
    property bool more: false

    readonly property bool worn: !Buds.notWorn(Earbuds.state)
    readonly property bool usable: Earbuds.trouble === ""
    readonly property var range: Earbuds.state?.caps?.ambient_level ?? null

    visible: Earbuds.shown
    spacing: 8

    ServiceRef { service: Earbuds; active: root.looking }

    component Words: Text {
        width: root.width; wrapMode: Text.Wrap; textFormat: Text.PlainText
        color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: root.theme.typeCaption
    }
    component Switch: CfgRow {
        id: sw
        property string setting: ""
        width: root.width
        visible: Earbuds.has(setting)
        CfgSwitch {
            checked: Earbuds.value(sw.setting) === true
            interactive: root.usable && !Earbuds.waiting(sw.setting)
            onToggled: v => Earbuds.set(sw.setting, v)
        }
    }
    component Choice: Column {
        id: ch
        property string setting: ""
        property string label: ""
        property alias options: pills.options
        width: root.width; spacing: 6
        visible: Earbuds.has(setting) && pills.options.length > 0
        Words { visible: ch.label !== ""; text: ch.label }
        CfgSegmented {
            id: pills
            width: parent.width
            enabled: root.usable
            value: Earbuds.value(ch.setting)
            onSelected: v => Earbuds.set(ch.setting, v)
        }
    }

    // ── What they are and where ──────────────────────────────────────────────
    Item {
        width: root.width; height: Math.max(names.height, act.height)
        Column {
            id: names
            anchors { left: parent.left; right: act.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
            spacing: 3
            Text { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; text: Earbuds.name
                   color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: root.theme.fs(13); font.weight: Font.Medium }
            Words {
                width: parent.width; visible: text !== ""
                text: Earbuds.moving ? "Connecting…" : Earbuds.connected ? "" : Earbuds.elsewhere
            }
            Flow {
                width: parent.width; spacing: 10; visible: Earbuds.connected
                Repeater {
                    model: Buds.batteries(Earbuds.state)
                    Row {
                        id: cell
                        required property var modelData
                        spacing: 4
                        Accessible.role: Accessible.StaticText
                        Accessible.name: modelData.text
                        Text { visible: cell.modelData.charging; text: "󰂄"; color: Theme.accentText; font.family: Theme.fontIcon; font.pixelSize: root.theme.fs(11) }
                        Text { text: cell.modelData.part; color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: root.theme.typeCaption }
                        Text { text: cell.modelData.level + "%"; color: cell.modelData.low ? Theme.danger : Theme.textPrimary; font.family: Theme.fontMono; font.pixelSize: root.theme.typeCaption }
                    }
                }
            }
        }
        CfgButton {
            id: act
            objectName: "earbudsAct"
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            visible: !Earbuds.connected || Earbuds.trouble !== ""
            width: visible ? implicitWidth : 0
            enabled: !Earbuds.moving
            variant: Earbuds.connected ? "default" : "accent"
            label: !Earbuds.connected ? "Use here" : Earbuds.state?.disabled ? "Turn on" : "Try again"
            Accessible.name: Earbuds.connected ? label : "Use " + Earbuds.name + " here"
            onClicked: Earbuds.connected ? Earbuds.retry() : Earbuds.useHere()
        }
    }
    Words { visible: text !== ""; color: Theme.danger; text: Earbuds.problem }
    Words { visible: text !== "" && Earbuds.problem === ""; text: Earbuds.trouble }

    // ── The controls, while they are here ────────────────────────────────────
    Column {
        width: root.width; spacing: 8
        visible: Earbuds.connected

        CfgSegmented {
            width: parent.width
            visible: Earbuds.has("noise")
            enabled: root.usable && root.worn
            opacity: enabled ? 1 : 0.38
            options: [{ value: "nc", label: "Cancel noise" }, { value: "ambient", label: "Ambient" }, { value: "off", label: "Off" }]
            value: Earbuds.value("noise")
            onSelected: v => Earbuds.set("noise", v)
        }
        Words { visible: Earbuds.has("noise") && root.usable && !root.worn; text: "Put one in to change noise control" }
        Column {
            width: parent.width; spacing: 4
            visible: Earbuds.value("noise") === "ambient"
            enabled: root.usable && root.worn
            CfgRow {
                width: root.width; label: "Level"
                visible: root.range !== null && Earbuds.value("auto-ambient") !== true
                CfgSlider {
                    id: level
                    width: 170; readoutWidth: 24
                    from: root.range ? root.range[0] : 0; to: root.range ? root.range[1] : 1
                    // Not one change for every pixel: where the pointer rests.
                    property int put: -1
                    value: put >= 0 ? put : Earbuds.value("ambient-level") ?? from
                    onMoved: v => { put = v; rest.restart() }
                    Timer { id: rest; interval: 150; onTriggered: { if (level.put !== Earbuds.value("ambient-level")) Earbuds.set("ambient-level", level.put); level.put = -1 } }
                }
            }
            Switch { setting: "auto-ambient"; label: "Adjust by itself" }
            Switch { setting: "focus-on-voice"; label: "Focus on voices" }
        }
        Switch { setting: "speak-to-chat"; label: "Speak-to-Chat"; description: "Music pauses while you talk" }

        CfgButton {
            label: root.more ? "Fewer settings" : "More settings"
            icon: root.more ? "󰅃" : "󰅀"
            onClicked: root.more = !root.more
        }
        Column {
            width: parent.width; spacing: 10
            visible: root.more
            Choice { setting: "equaliser"; label: "Equaliser"; options: Buds.presets(Earbuds.state) }
            Switch { setting: "dsee"; label: "DSEE Extreme"; description: "Fills in what compression took out" }
            Choice {
                setting: "connection-mode"
                label: "Bluetooth connection" + (Earbuds.state?.codec ? ", now " + Earbuds.state.codec : "") + ". A change reconnects them."
                options: [{ value: "quality", label: "Quality" }, { value: "stable", label: "Stable" }, { value: "low-latency", label: "Low delay" }]
            }
            Switch { setting: "multipoint"; label: "Two devices at once"; description: "A change reconnects them" }
            Repeater {
                model: Earbuds.state?.devices ?? []
                CfgRow {
                    id: dev
                    required property var modelData
                    readonly property string setting: modelData.connected ? "play-from" : "connect-device"
                    width: root.width; plainText: true
                    label: modelData.name; description: modelData.playing ? "Playing" : modelData.connected ? "Connected to them" : "Not connected to them"
                    CfgButton {
                        visible: !dev.modelData.playing
                        enabled: root.usable && !Earbuds.waiting(dev.setting)
                        label: dev.modelData.connected ? "Play from it" : "Connect"
                        Accessible.name: label + ": " + dev.modelData.name
                        onClicked: Earbuds.set(dev.setting, dev.modelData.address)
                    }
                }
            }
            Choice { setting: "touch-left"; label: "Taps on the left"; options: root.taps }
            Choice { setting: "touch-right"; label: "Taps on the right"; options: root.taps }
            Switch { setting: "pause-when-removed"; label: "Pause when one is taken out" }
            Switch { setting: "one-bud-noise"; label: "Noise cancelling with one earbud" }
            Switch { setting: "sidetone"; label: "Hear your own voice in calls" }
            Choice {
                setting: "auto-power-off"; label: "Turn off by themselves"
                options: [{ value: "when-removed", label: "When taken out" }, { value: "5-min", label: "5 min" }, { value: "15-min", label: "15 min" }, { value: "30-min", label: "30 min" },
                          { value: "1-hour", label: "1 hour" }, { value: "3-hours", label: "3 hours" }, { value: "never", label: "Never" }]
            }
        }
    }
    readonly property var taps: [{ value: "playback", label: "Play and skip" }, { value: "noise", label: "Noise control" }, { value: "none", label: "Nothing" }]
}
