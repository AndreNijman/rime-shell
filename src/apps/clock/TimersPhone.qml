import QtQuick
import "../../"
import "../../mobile"
import "../../components"
import "../../services"
import "clock.js" as Fmt

// The phone's timers: one large, the others in a list under it. A tap on another makes that the large one.
Item {
    id: root
    property var app: null
    readonly property ThemeSet theme: Phone.theme
    property string chosen: ""
    readonly property var front: ClockService.timers.find(t => t.id === root.chosen)
                              ?? ClockService.timers.filter(t => t.next !== 0).sort((a, b) => a.next - b.next)[0] ?? ClockService.timers[0] ?? null
    readonly property bool running: root.front !== null && root.front.next !== 0
    readonly property bool counting: root.app !== null && root.app.inFront && root.visible && ClockService.timers.some(t => t.next !== 0)
    ServiceRef { service: Time; active: root.counting }
    // secondsDate stands still while nothing counts, so never before the last change.
    function rest(t) {
        const ms = t.next !== 0 ? t.next - Math.max(Time.secondsDate.getTime(), t.changed) : t.left
        return Fmt.count(Math.min(ms, Math.max(t.length, 60000)), false)
    }

    Flickable {
        anchors.fill: parent
        clip: true; boundsBehavior: Flickable.StopAtBounds
        contentHeight: column.height + root.theme.px(16)
        Column {
            id: column
            width: parent.width
            Item { width: 1; height: root.theme.px(28) }
            Words {
                visible: root.front === null
                anchors.horizontalCenter: parent.horizontalCenter
                height: root.theme.px(110); verticalAlignment: Text.AlignVCenter; quiet: true
                text: ClockService.available ? "No timers running" : "The alarm service isn't running."
            }
            BigTime {
                visible: root.front !== null
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.front ? root.rest(root.front) : "0:00"; quiet: !root.running; size: text.length > 5 ? 92 : 132
            }
            Words {
                visible: root.front !== null
                topPadding: root.theme.px(14)
                anchors.horizontalCenter: parent.horizontalCenter
                quiet: true
                text: root.front ? [root.front.label, Fmt.length(root.front.length), root.running ? "" : "Paused"].filter(t => t).join(", ") : ""
            }
            Item { visible: root.front !== null; width: 1; height: root.theme.px(20) }
            Row {
                visible: root.front !== null
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: root.theme.px(10)
                TouchButton { width: root.theme.px(124); height: root.theme.px(52); label: "Remove"; name: "Remove this timer"; fill: Look.raised; onTapped: ClockService.remove(root.front.id) }
                TouchButton { width: root.theme.px(124); height: root.theme.px(52); label: root.running ? "Pause" : "Go on"; fill: Look.accent; ink: Look.accentInk; onTapped: ClockService.setOn(root.front.id, !root.running) }
            }
            Item { width: 1; height: root.theme.px(30) }
            Rectangle {
                x: root.theme.px(16); width: parent.width - 2 * x; height: rows.height
                radius: root.theme.px(26); color: Look.group
                Column {
                    id: rows
                    width: parent.width
                    component Line: TouchButton {
                        id: line
                        property string end: ""
                        property string words: ""
                        property string sign: "󰔛"
                        width: rows.width; height: root.theme.px(60); radius: root.theme.px(26)
                        Rectangle {
                            id: tile
                            x: root.theme.px(14); anchors.verticalCenter: parent.verticalCenter
                            width: root.theme.px(34); height: width; radius: root.theme.px(11); color: Look.iconGround
                            Text { anchors.centerIn: parent; text: line.sign; color: Look.accentText; font.family: Theme.fontIcon; font.pixelSize: root.theme.fs(20) }
                        }
                        Words { anchors { left: tile.right; leftMargin: root.theme.px(14); right: tail.left; verticalCenter: parent.verticalCenter } text: line.words; size: 16 }
                        Words { id: tail; anchors { right: parent.right; rightMargin: root.theme.px(18); verticalCenter: parent.verticalCenter } text: line.end; quiet: true; numbers: true }
                    }
                    Repeater {
                        // By id, so that a finger on one is not lost when another changes.
                        model: ClockService.timers.map(t => t.id).filter(id => id !== root.front?.id)
                        Line {
                            required property string modelData
                            readonly property var timer: ClockService.timers.find(t => t.id === modelData) ?? null
                            words: timer ? timer.label || Fmt.length(timer.length) : ""; end: timer ? root.rest(timer) : ""
                            name: "Show the timer " + words
                            onTapped: root.chosen = modelData
                            Rectangle { x: root.theme.px(62); anchors.bottom: parent.bottom; width: parent.width - x; height: 1; color: Look.divider }
                        }
                    }
                    Line { sign: "󰐕"; words: "New timer"; name: "Add a timer"; enabled: ClockService.available; onTapped: root.app.add("timer") }
                }
            }
        }
    }
}
