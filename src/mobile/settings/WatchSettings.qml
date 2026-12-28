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
