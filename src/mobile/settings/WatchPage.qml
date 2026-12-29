import QtQuick
import "../"
import "../../"
import "../../services"
import "../../apps/kit"

// The watch joined to this phone (WatchService).
Column {
    id: root
    width: parent ? parent.width : 0
    readonly property ThemeSet theme: Phone.theme
    readonly property var watch: WatchService
    readonly property bool joining: watch.pairing === "searching" || watch.pairing === "confirm"
    property bool forgetting: false
    readonly property string title: watch.paired ? watch.name || "Watch" : "Watch"

    SetNote { visible: !root.watch.available; text: "This system has nothing that talks to a watch." }

    // ── None yet ────────────────────────────────────────────────────────────
    SetNote { visible: pair.visible; text: "Open Rime on the watch and tap Pair, then tap here." }
    PillButton {
        id: pair
        visible: root.watch.available && !root.watch.paired && !root.joining
        x: -root.theme.px(PhoneLook.inset - PhoneLook.edge); width: parent.width - 2 * x; strong: true; label: "Pair a watch"
        onTapped: root.watch.pair()
    }
    SetNote { wrong: true; text: !root.watch.paired && root.watch.pairing === "failed" ? root.watch.pairingError || "The watch did not pair" : "" }
    SetGroup {
        visible: !root.watch.paired && root.watch.pairing === "searching"
        SetRow { tappable: false; label: "Looking for a watch"; detail: "Keep it close, with Pair open on it" }
    }
    Column {
        visible: !root.watch.paired && root.watch.pairing === "confirm"
        width: parent.width; spacing: root.theme.px(8); bottomPadding: root.theme.px(10)
        SetNote { text: "Is this the number on the watch?" }
        Row {
            spacing: root.theme.px(26)
            Repeater {
                model: root.watch.pairingCode.split(" ")
                TallDigits {
                    required property string modelData
                    text: modelData; height: root.theme.px(78); wide: root.theme.px(34); stroke: root.theme.px(8); gap: root.theme.px(9)
                    ink: PhoneLook.pageInk
                }
            }
        }
        Row {
            width: parent.width; spacing: root.theme.px(8); topPadding: root.theme.px(16)
            PillButton { width: (parent.width - parent.spacing) / 2; label: "No"; name: "The numbers differ"; onTapped: root.watch.confirm(false) }
            PillButton { width: (parent.width - parent.spacing) / 2; strong: true; label: "Yes, pair"; onTapped: root.watch.confirm(true) }
        }
    }

    // ── The one it has ──────────────────────────────────────────────────────
    SetFigure {
        visible: root.watch.connected && root.watch.battery >= 0
        value: root.watch.battery
        head: root.watch.charging ? "Charging" : "Per cent charged"
        detail: root.watch.battery <= 15 && !root.watch.charging ? "Charge it soon" : ""
    }
    SetNote { text: !root.watch.paired || root.watch.connected ? "" : "Not connected. It joins again by itself once it is near." }
    SetGroup {
        visible: root.watch.paired
        SetSwitch {
            label: "Notifications on the watch"; detail: "Do not disturb is one switch for both"
            on: root.watch.notify
            onToggled: root.watch.setNotify(!on)
        }
        SetSwitch {
            label: "Calls on the watch"; detail: "It rings, and you can answer there"
            on: root.watch.calls
            onToggled: root.watch.setCalls(!on)
        }
        SetSwitch {
            label: "Music on the watch"; detail: "What is playing, with its controls"
            on: root.watch.media
            onToggled: root.watch.setMedia(!on)
        }
        SetRow {
            enabled: root.watch.connected
            label: root.watch.finding ? "Stop ringing the watch" : "Ring the watch"
            detail: root.watch.finding ? "It is ringing" : "To find it"
            onTapped: root.watch.find(!root.watch.finding)
        }
    }

    WatchComputers { visible: root.watch.paired; width: parent.width }

    // ── The watch itself, while it is here to answer ────────────────────────
    WatchFaces { visible: root.watch.connected && root.watch.faces.length > 0 }
    SetGroup {
        id: own
        title: "The watch itself"
        visible: root.watch.connected && root.watch.settings.length > 0
        readonly property var autoBrightness: root.watch.setting("auto_brightness")
        component Switch: SetSwitch {
            property string key
            readonly property var here: root.watch.setting(key)
            visible: here !== null
            on: here !== null && here.value > 0
            onToggled: root.watch.setSetting(key, on ? 0 : 1)
        }
        component Slide: SetSlider {
            id: slide
            property string key
            readonly property var here: root.watch.setting(key)
            visible: here !== null
            value: here ? (here.value - here.min) / (here.max - here.min) : 0
            says: Math.round(value * 100) + "%"
            onMoved: v => { later.to = v; if (!later.running) later.start() }
            // Bluetooth is slower than a finger: where it is now, a few times a second.
            Timer { id: later; property real to: 0; interval: 150
                onTriggered: if (slide.here) root.watch.setSetting(slide.key, slide.here.min + to * (slide.here.max - slide.here.min)) }
        }
        Switch { key: "always_on"; label: "Watch always shows the time"; detail: "Uses more of its battery" }
        Switch { key: "tilt_to_wake"; label: "Watch wakes when the wrist turns" }
        Switch { key: "touch_to_wake"; label: "Watch wakes on a tap" }
        Switch { key: "auto_brightness"; label: "Watch brightness follows the light" }
        Slide { key: "brightness"; sign: "sun"; label: "Watch brightness"; enabled: own.autoBrightness === null || own.autoBrightness.value === 0 }
        Slide { key: "volume"; sign: "vol"; label: "Watch volume" }
        SetChoice {
            readonly property var here: root.watch.setting("screen_timeout")
            visible: here !== null
            label: "Watch screen turns off after"
            options: [{ value: 15, label: "15 sec" }, { value: 30, label: "30 sec" }, { value: 60, label: "1 min" }]
            value: here ? here.value : 0
            onChosen: v => root.watch.setSetting("screen_timeout", v)
        }
    }
    SetGroup {
        visible: root.watch.paired
        SetRow {
            label: "Forget this watch"
            detail: "To pair it again, first remove this phone in the watch's Bluetooth settings"
            onTapped: root.forgetting = !root.forgetting
        }
        Row {
            visible: root.forgetting
            width: parent.width; spacing: root.theme.px(8); bottomPadding: root.theme.px(14)
            PillButton { width: (parent.width - parent.spacing) / 2; label: "Keep it"; onTapped: root.forgetting = false }
            PillButton { width: (parent.width - parent.spacing) / 2; strong: true; label: "Forget"; onTapped: { root.forgetting = false; root.watch.forget() } }
        }
    }
}
