import QtQuick
import "../"
import "../services"
import "../apps/clock/clock.js" as Words

// What is ringing, with two buttons big enough for a hand that is still asleep. On the lock and over an app it is the
// same card in the same place.
Rectangle {
    id: root
    readonly property ThemeSet theme: Phone.theme
    readonly property var ringing: ClockService.ringing
    readonly property bool shown: root.ringing.length > 0
    property var items: []              // the last that rang, while it goes
    onRingingChanged: if (root.ringing.length > 0) root.items = root.ringing
    readonly property var first: root.items[0] ?? null
    readonly property bool alarm: root.items.some(i => i.kind === "alarm")
    // A finger already on its way to something else doesn't answer it.
    property bool ready: false
    onShownChanged: { root.ready = false; if (root.shown) soon.restart(); move.run(root.shown ? 1 : 0) }
    Timer { id: soon; interval: 500; onTriggered: root.ready = true }
    Component.onCompleted: if (root.shown) { root.items = root.ringing; soon.restart(); move.run(1) }

    // Up from under the edge of the screen, and back there once it is answered.
    property real under: 0              // from its foot to that edge
    readonly property bool here: root.shown || move.value > 0
    Glide { id: move; role: "release"; epsilon: 0.002 }
    transform: Translate { y: (1 - Math.max(0, Math.min(1, move.value))) * (root.height + root.under) }
    visible: root.here
    height: body.implicitHeight + root.theme.px(26 + 22)
    radius: root.theme.px(PhoneLook.corner.card)
    color: PhoneLook.block

    // What it is, once: a timer of an hour or more says its length here, as
    // 1:30 in numerals would be read as minutes.
    readonly property bool long: root.first !== null && root.first.kind === "timer" && root.first.length >= 3600000
    readonly property string what: !root.first ? "" : root.first.label || (root.first.kind === "alarm" ? "Alarm" : "Timer")
    readonly property string when: !root.first ? "" : root.first.kind === "alarm" ? Words.time(root.first.hour, root.first.minute, Time.use24h)
        : Math.floor(root.first.length / 60000) + ":" + String(Math.round(root.first.length / 1000) % 60).padStart(2, "0")

    Accessible.role: Accessible.AlertMessage
    Accessible.name: title.text + ", " + (root.long ? "" : root.when)

    MouseArea { anchors.fill: parent }          // nothing falls through
    Column {
        id: body
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: root.theme.px(26) }
        Text {
            id: title
            width: parent.width; elide: Text.ElideRight
            text: root.what + (root.long ? ", " + Words.length(root.first.length) : "")
                  + (root.items.length > 1 ? ", and " + (root.items.length - 1) + " more" : "")
            textFormat: Text.PlainText; color: PhoneLook.blockInk
            font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.row); font.weight: Font.DemiBold
        }
        Item { width: 1; height: root.theme.px(16) }
        TallDigits { visible: !root.long; text: root.long ? "" : root.when; height: root.theme.px(96); ink: PhoneLook.blockInk }
        Item { width: 1; height: root.theme.px(24); visible: !root.long }
        TouchButton {
            width: parent.width; height: root.theme.px(70)
            fill: PhoneLook.blockInk; name: "Stop"
            onTapped: if (root.ready) ClockService.stop()
            Text { anchors.centerIn: parent; text: "Stop"; color: PhoneLook.block; font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.row); font.weight: Font.DemiBold }
        }
        Item { width: 1; height: root.theme.px(PhoneLook.gap) }
        TouchButton {
            width: parent.width; height: root.theme.px(66); ring: PhoneLook.blockInk
            name: root.alarm ? "Snooze 10 min" : "1 more min"
            onTapped: if (root.ready) ClockService.snooze()
            Text { anchors.centerIn: parent; text: parent.name; color: PhoneLook.blockInk; font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.row); font.weight: Font.DemiBold }
        }
    }
}
