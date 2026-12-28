import QtQuick
import "../"
import "../services"
import "../apps/clock/clock.js" as Words

// What is ringing, with two buttons big enough for a hand that is still asleep. On the lock and over an app it is the
// same card in the same place.
Rectangle {
    id: root
    readonly property ThemeSet theme: Phone.theme
    readonly property var items: ClockService.ringing
    readonly property bool shown: root.items.length > 0
    readonly property var first: root.items[0] ?? null
    readonly property bool alarm: root.items.some(i => i.kind === "alarm")
    // A finger already on its way to something else doesn't answer it.
    property bool ready: false
    onShownChanged: { root.ready = false; if (root.shown) soon.restart() }
    Timer { id: soon; interval: 500; onTriggered: root.ready = true }
    Component.onCompleted: if (root.shown) soon.restart()

    visible: root.shown
    height: body.implicitHeight + 2 * root.theme.px(18)
    radius: root.theme.px(28)
    color: Theme.surfaceRaised
    border.width: root.theme.px(2); border.color: Theme.active

    Accessible.role: Accessible.AlertMessage
    Accessible.name: title.text + ", " + about.text

    MouseArea { anchors.fill: parent }          // nothing falls through
    Column {
        id: body
        x: root.theme.px(18); y: x
        width: parent.width - 2 * x
        spacing: root.theme.px(10)
        Text {
            id: title
            width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
            text: !root.first ? "" : root.first.label || (root.first.kind === "alarm" ? "Alarm" : "Timer")
            textFormat: Text.PlainText; color: Theme.textPrimary
            font.family: Theme.fontUi; font.pixelSize: root.theme.fs(26); font.weight: Font.DemiBold
        }
        Text {
            id: about
            width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
            text: {
                const i = root.first
                if (!i) return ""
                const what = i.kind === "timer" ? Words.length(i.length) + " timer"
                    : Words.time(i.hour, i.minute, Time.use24h) + " " + Words.meridiem(i.hour, Time.use24h)
                return what.trim() + (root.items.length > 1 ? ", and " + (root.items.length - 1) + " more" : "")
            }
            color: Theme.textSecondary
            font.family: Theme.fontUi; font.pixelSize: root.theme.fs(15)
        }
        Item { width: 1; height: root.theme.px(2) }
        TouchButton {
            width: parent.width; height: root.theme.px(76); radius: root.theme.px(24)
            fill: Theme.active; ink: Theme.onAccent
            label: root.alarm ? "Snooze 10 minutes" : "One more minute"
            onTapped: if (root.ready) ClockService.snooze()
        }
        TouchButton {
            width: parent.width; height: root.theme.px(76); radius: root.theme.px(24)
            fill: Theme.surfaceHigh
            label: "Stop"
            onTapped: if (root.ready) ClockService.stop()
        }
    }
}
