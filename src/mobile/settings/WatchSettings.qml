import QtQuick
import "../"
import "../../"
import "../../services"

// The watch joined to this phone (WatchService). Not here at all on a system
// without rime-watch.
SetGroup {
    id: root
    readonly property ThemeSet theme: Phone.theme
    readonly property var watch: WatchService
    readonly property bool joining: watch.pairing === "searching" || watch.pairing === "confirm"
    property bool forgetting: false
    title: "Watch"
    visible: watch.available

    // ── None yet ────────────────────────────────────────────────────────────
    SetRow {
        visible: !root.watch.paired && !root.joining
        glyph: "󰖉"; label: "Pair a watch"; detail: "Open Rime on the watch and tap Pair, then tap here"
        onTapped: root.watch.pair()
    }
    SetNote { wrong: true; text: !root.watch.paired && root.watch.pairing === "failed" ? root.watch.pairingError || "The watch did not pair" : "" }
    SetRow { visible: !root.watch.paired && root.watch.pairing === "searching"; tappable: false; glyph: "󰖉"; label: "Looking for a watch"; detail: "Keep it close, with Pair open on it" }
    Column {
        visible: !root.watch.paired && root.watch.pairing === "confirm"
        width: parent.width; spacing: root.theme.px(8); bottomPadding: root.theme.px(10)
        SetNote { text: "Is this the number on the watch?" }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.watch.pairingCode; textFormat: Text.PlainText; color: Theme.textPrimary
            font.family: PhoneLook.font; font.pixelSize: root.theme.fs(34); font.weight: Font.DemiBold; font.letterSpacing: root.theme.px(4)
        }
        Row {
            anchors { right: parent.right; rightMargin: root.theme.px(18) }
            spacing: root.theme.px(8)
            TouchButton { label: "No"; name: "The numbers differ"; onTapped: root.watch.confirm(false) }
            TouchButton { label: "Yes, pair"; fill: Theme.active; ink: Theme.onAccent; onTapped: root.watch.confirm(true) }
        }
    }

    // ── The one it has ──────────────────────────────────────────────────────
    SetRow {
        visible: root.watch.paired; tappable: false
        glyph: "󰖉"; label: root.watch.name || "Watch"
        detail: !root.watch.connected ? "Not connected"
              : root.watch.battery < 0 ? "Connected"
              : "Connected, " + root.watch.battery + "%" + (root.watch.charging ? ", charging" : "")
    }
    SetSwitch {
        visible: root.watch.paired
        glyph: "󰂚"; label: "Notifications on the watch"; detail: "Do not disturb is one switch for both"
        on: root.watch.notify
        onToggled: root.watch.setNotify(!on)
    }
    SetSwitch {
        visible: root.watch.paired
        glyph: "󰏲"; label: "Calls on the watch"; detail: "It rings, and you can answer there"
        on: root.watch.calls
        onToggled: root.watch.setCalls(!on)
    }
    SetSwitch {
        visible: root.watch.paired
        glyph: "󰝚"; label: "Music on the watch"; detail: "What is playing, with its controls"
        on: root.watch.media
        onToggled: root.watch.setMedia(!on)
    }
    SetRow {
        visible: root.watch.paired; enabled: root.watch.connected
        glyph: "󰂞"; label: root.watch.finding ? "Stop ringing the watch" : "Ring the watch"
        detail: root.watch.finding ? "It is ringing" : "To find it"
        onTapped: root.watch.find(!root.watch.finding)
    }

    WatchComputers { visible: root.watch.paired; width: parent.width }

    // ── The watch itself, while it is here to answer ────────────────────────
    WatchFaces { visible: root.watch.connected && root.watch.faces.length > 0 }
    Column {
        id: own
        visible: root.watch.connected && root.watch.settings.length > 0
        width: parent.width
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
        Switch { key: "always_on"; glyph: "󰥔"; label: "Watch always shows the time"; detail: "Uses more of its battery" }
        Switch { key: "tilt_to_wake"; glyph: "󰹈"; label: "Watch wakes when the wrist turns" }
        Switch { key: "touch_to_wake"; glyph: "󰆽"; label: "Watch wakes on a tap" }
        Switch { key: "auto_brightness"; glyph: "󰃡"; label: "Watch brightness follows the light" }
        Slide { key: "brightness"; glyph: "󰃠"; label: "Watch brightness"; enabled: own.autoBrightness === null || own.autoBrightness.value === 0 }
        Slide { key: "volume"; glyph: "󰕾"; label: "Watch volume" }
        SetChoice {
            readonly property var here: root.watch.setting("screen_timeout")
            visible: here !== null
            label: "Watch screen turns off after"
            options: [{ value: 15, label: "15 sec" }, { value: 30, label: "30 sec" }, { value: 60, label: "1 min" }]
            value: here ? here.value : 0
            onChosen: v => root.watch.setSetting("screen_timeout", v)
        }
    }
    SetRow {
        visible: root.watch.paired
        glyph: "󰆴"; label: "Forget this watch"
        detail: "To pair it again, first remove this phone in the watch's Bluetooth settings"
        onTapped: root.forgetting = !root.forgetting
    }
    Row {
        visible: root.watch.paired && root.forgetting
        anchors { right: parent.right; rightMargin: root.theme.px(18) }
        spacing: root.theme.px(8); bottomPadding: root.theme.px(10)
        TouchButton { label: "Keep it"; onTapped: root.forgetting = false }
        TouchButton { label: "Forget"; fill: Theme.danger; ink: Theme.background; onTapped: { root.forgetting = false; root.watch.forget() } }
    }
}
