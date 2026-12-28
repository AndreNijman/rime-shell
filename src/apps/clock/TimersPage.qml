import QtQuick
import "../../"
import "../../mobile"
import "../../components"
import "../../services"
import "clock.js" as Fmt

Item {
    id: root
    property var app: null
    readonly property ThemeSet theme: Phone.theme
    readonly property bool wide: root.app !== null && root.app.wide
    // The seconds are only drawn while there are some to look at.
    readonly property bool counting: root.app !== null && root.app.inFront && root.visible && ClockService.timers.some(t => t.next !== 0)
    ServiceRef { service: Time; active: root.counting }

    ListView {
        id: list
        anchors { fill: parent; leftMargin: root.theme.px(12); rightMargin: root.theme.px(12); bottomMargin: root.wide ? 0 : add.height + root.theme.px(20) }
        clip: true
        spacing: root.theme.px(8)
        boundsBehavior: Flickable.StopAtBounds
        model: ClockService.timers
        header: Item { width: 1; height: root.wide ? 0 : Math.max(0, list.height - list.count * (root.theme.px(112) + list.spacing)) }
        delegate: Rectangle {
            id: row
            required property var modelData
            readonly property bool running: modelData.next !== 0
            // secondsDate stands still while nothing counts, so never before the last change.
            readonly property real rest: running ? modelData.next - Math.max(Time.secondsDate.getTime(), modelData.changed) : modelData.left
            width: ListView.view.width; height: root.theme.px(112)
            radius: root.theme.px(24); color: Theme.surfaceRaised
            Words {
                id: count
                x: root.theme.px(20); y: root.theme.px(14)
                text: Fmt.count(Math.min(row.rest, Math.max(row.modelData.length, 60000)), false); numbers: true; size: 40; quiet: !row.running
            }
            Words {
                anchors { left: count.left; right: hold.left; bottom: bar.top; bottomMargin: root.theme.px(10) }
                quiet: true; size: 14
                text: [row.modelData.label, Fmt.length(row.modelData.length), row.running ? "" : "Paused"].filter(t => t).join(" · ")
            }
            Rectangle {
                id: bar
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: root.theme.px(20); bottomMargin: root.theme.px(12) }
                height: root.theme.px(4); radius: height / 2; color: Theme.surfaceSelected
                Rectangle { width: parent.width * Math.max(0, Math.min(1, row.rest / row.modelData.length)); height: parent.height; radius: height / 2; color: Theme.active }
            }
            TouchButton {
                id: hold
                anchors { right: gone.left; rightMargin: root.theme.px(4); top: parent.top; topMargin: root.theme.px(16) }
                width: root.theme.px(56); height: width
                glyph: row.running ? "󰏤" : "󰐊"; name: row.running ? "Pause" : "Go on"; fill: Theme.surfaceHigh
                onTapped: ClockService.setOn(row.modelData.id, !row.running)
            }
            TouchButton {
                id: gone
                anchors { right: parent.right; rightMargin: root.theme.px(14); top: hold.top }
                width: root.theme.px(56); height: width
                glyph: "󰅖"; name: "Remove this timer"
                onTapped: ClockService.remove(row.modelData.id)
            }
        }
    }
    Words {
        visible: list.count === 0
        anchors { bottom: add.top; bottomMargin: root.wide ? parent.height / 2 : root.theme.px(28); horizontalCenter: parent.horizontalCenter }
        quiet: true
        text: ClockService.available ? "No timers running" : "The alarm service isn't running."
    }
    TouchButton {
        id: add
        visible: !root.wide
        anchors { bottom: parent.bottom; bottomMargin: root.theme.px(12); right: parent.right; rightMargin: root.theme.px(12) }
        width: root.theme.px(150); height: root.theme.px(60); radius: root.theme.px(22)
        enabled: ClockService.available
        glyph: "󰐕"; label: "Timer"; name: "Add a timer"; fill: Theme.active; ink: Theme.onAccent
        onTapped: root.app.add("timer")
    }
}
