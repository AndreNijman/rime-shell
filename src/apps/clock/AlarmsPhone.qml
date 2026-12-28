import QtQuick
import Quickshell
import "../../"
import "../../mobile"
import "../../services"
import "../kit"
import "clock.js" as Fmt

// The phone's alarms: the next one to ring as the page's coloured block, the others as rows in a card under it.
Item {
    id: root
    property var app: null
    readonly property ThemeSet theme: Phone.theme
    // As they were while an editor lies over the page or slides away: what it changed is then seen to change.
    property var alarms: []
    readonly property var latest: ClockService.alarms
    readonly property bool still: root.app === null || !root.app.sliding
    onLatestChanged: root.take()
    onStillChanged: root.take()
    Component.onCompleted: root.take()
    function take() { if (root.still) root.alarms = root.latest }
    // Switched off in the block, an alarm stays there while the page is open: a second tap turns the same one back on.
    property string held: ""
    readonly property var front: root.alarms.find(a => a.id === root.held)
                              ?? root.alarms.filter(a => a.next > 0).sort((a, b) => a.next - b.next)[0] ?? null
    readonly property var others: root.alarms.filter(a => a.id !== root.front?.id)

    // What is there when the page opens is simply there; what changes after that moves.
    property bool live: false
    readonly property bool moves: root.live && !Motion.reduced
    Timer { running: ClockService.available; interval: 100; onTriggered: root.live = true }

    function clock(a) { return Fmt.time(a.hour, a.minute, Time.use24h) }
    function half(a) { return Fmt.meridiem(a.hour, Time.use24h) }
    function rings(a) { return "Rings " + Fmt.until(a.next - Time.date.getTime()) }
    function flip(a) { root.held = a.id === root.front?.id && a.next !== 0 ? a.id : ""; ClockService.setOn(a.id, a.next === 0) }

    Flickable {
        id: scroll
        anchors { fill: parent; leftMargin: root.theme.px(12); rightMargin: root.theme.px(12) }
        clip: true; boundsBehavior: Flickable.StopAtBounds
        contentHeight: column.height + (root.app ? root.app.covered : 0)
        Column {
            id: column
            width: parent.width
            spacing: root.theme.px(10)

            // Comes from above, and the others make room for it.
            Item {
                visible: height > 0
                width: parent.width; height: root.front ? block.height : 0
                clip: height < block.height
                Behavior on height { enabled: root.moves; Soft {} }
                Rectangle {
                    id: block
                    anchors.bottom: parent.bottom
                    property var of: ({ hour: 0, minute: 0, days: 0, label: "", next: 0 })
                    readonly property var now: root.front
                    onNowChanged: if (now) of = now
                    Component.onCompleted: if (now) of = now
                    readonly property string named: of.label || Fmt.days(of.days) || "Once"
                    width: parent.width; height: root.theme.px(206)
                    radius: root.theme.px(34); color: Look.block
                    activeFocusOnTab: Phone.desk; Keys.onReturnPressed: root.app.change(block.of); Keys.onSpacePressed: root.app.change(block.of)
                    border.width: Phone.desk && activeFocus ? root.theme.px(2) : 0; border.color: Look.accent
                    Accessible.role: Accessible.Button
                    Accessible.name: "Change the alarm at " + root.clock(of) + " " + root.half(of)
                    Accessible.onPressAction: root.app.change(block.of)
                    Rectangle { anchors.fill: parent; radius: parent.radius; color: Look.blockInk; opacity: blockArea.pressed ? 0.08 : 0 }
                    MouseArea { id: blockArea; anchors.fill: parent; onClicked: root.app.change(block.of) }
                    Column {
                        anchors { left: parent.left; leftMargin: root.theme.px(22); right: digits.left; rightMargin: root.theme.px(10); top: parent.top; topMargin: root.theme.px(20) }
                        spacing: root.theme.px(5)
                        Words { width: parent.width; text: block.named; size: 24; strong: true; font.letterSpacing: -0.02 * Phone.theme.fs(size); color: Look.blockInk; wrapMode: Text.Wrap; maximumLineCount: 2; lineHeight: 0.95 }
                        Words {
                            width: parent.width; color: Look.blockSecond; wrapMode: Text.Wrap; maximumLineCount: 3
                            text: [block.of.snoozed ? "Snoozed" : block.of.label ? Fmt.days(block.of.days) : "", block.of.next === 0 ? "Off" : root.rings(block.of)].filter(t => t).join("\n")
                        }
                    }
                    Toggle {
                        // The room around it reaches past the edge that its track stands on.
                        anchors { left: parent.left; leftMargin: root.theme.px(17); bottom: parent.bottom; bottomMargin: root.theme.px(12) }
                        onBlock: true; on: block.of.next !== 0; name: root.clock(block.of) + " " + root.half(block.of) + " " + block.of.label
                        onToggled: root.flip(block.of)
                    }
                    Digits {
                        id: digits
                        readonly property bool long: text.length > 4
                        anchors { right: meridiem.left; rightMargin: meridiem.text ? root.theme.px(6) : 0; verticalCenter: parent.verticalCenter }
                        height: root.theme.px((long ? 128 : 162) - (meridiem.text ? 14 : 0))
                        wide: height * (long ? 0.35 : 0.37); stroke: height * 0.088; gap: height * 0.062
                        text: root.clock(block.of); ink: Look.blockInk
                    }
                    Words {
                        id: meridiem
                        anchors { right: parent.right; rightMargin: root.theme.px(22) }
                        y: digits.y + digits.height - baselineOffset
                        text: root.half(block.of); color: Look.blockSecond
                    }
                }
            }

            Rectangle {
                visible: height > 0
                width: parent.width; height: root.others.length > 0 ? root.others.length * rows.each + 2 * rows.y : 0
                Behavior on height {
                    enabled: root.moves
                    SequentialAnimation {
                        // After what leaves has gone.
                        PauseAnimation { duration: root.others.length < rows.count ? Motion.softLeave : 0 }
                        Soft { duration: Motion.softGap }
                    }
                }
                radius: root.theme.px(30); color: Look.group
                ListView {
                    id: rows
                    readonly property real each: root.theme.px(120)
                    y: root.theme.px(3); width: parent.width; height: parent.height - 2 * y
                    interactive: false; clip: true
                    cacheBuffer: 100000
                    add: Transition {
                        enabled: root.moves
                        Soft { property: "opacity"; from: 0; to: 1 }
                        Soft { property: "y"; from: ViewTransition.destination.y - root.theme.px(14) }
                    }
                    // One that was still coming ends whole.
                    addDisplaced: Transition { enabled: root.moves; Soft { property: "y" } Soft { property: "opacity"; to: 1 } }
                    remove: Transition {
                        enabled: root.moves
                        Soft { property: "x"; to: root.theme.px(90); duration: Motion.softLeave }
                        Soft { property: "opacity"; to: 0; duration: Motion.softLeave }
                    }
                    removeDisplaced: Transition {
                        enabled: root.moves
                        SequentialAnimation { PauseAnimation { duration: Motion.softLeave } Soft { property: "y"; duration: Motion.softGap } }
                        Soft { property: "opacity"; to: 1; duration: Motion.softLeave }
                    }
                    model: ScriptModel { values: root.others.map(a => a.id) }       // by id, so that a change moves nothing
                    delegate: Rectangle {
                        id: row
                        required property string modelData
                        // One on its way out keeps what it said.
                        property var alarm: ({ hour: 0, minute: 0, days: 0, label: "", next: 0 })
                        readonly property var now: root.alarms.find(a => a.id === modelData) ?? null
                        onNowChanged: if (now) alarm = now
                        Component.onCompleted: if (now) alarm = now
                        required property int index
                        readonly property bool on: alarm.next !== 0
                        width: rows.width; height: rows.each
                        radius: root.theme.px(27); color: "transparent"
                        activeFocusOnTab: Phone.desk; Keys.onReturnPressed: root.app.change(row.alarm); Keys.onSpacePressed: root.app.change(row.alarm)
                        border.width: Phone.desk && activeFocus ? root.theme.px(2) : 0; border.color: Look.accent
                        Accessible.role: Accessible.Button
                        Accessible.name: "Change the alarm at " + tall.text + " " + half.text
                        Accessible.onPressAction: root.app.change(row.alarm)
                        Rectangle { visible: row.index > 0; x: root.theme.px(20); width: parent.width - 2 * x; height: 1; color: Look.divider }
                        Rectangle { anchors { fill: parent; margins: root.theme.px(3) } radius: root.theme.px(27); color: Look.ink; opacity: area.pressed ? 0.08 : 0 }
                        MouseArea { id: area; anchors.fill: parent; onClicked: root.app.change(row.alarm) }
                        Digits { id: tall; x: root.theme.px(20); y: root.theme.px(17); height: root.theme.px(62); text: root.clock(row.alarm) }
                        Words { id: half; x: tall.x + tall.width + root.theme.px(8); y: tall.y + tall.height - baselineOffset; text: root.half(row.alarm); quiet: true }
                        Words {
                            anchors { left: parent.left; leftMargin: tall.x; right: knob.left; bottom: parent.bottom; bottomMargin: root.theme.px(14) }
                            quiet: true
                            text: [row.alarm.label, row.alarm.snoozed ? "Snoozed" : Fmt.days(row.alarm.days) || (row.alarm.label ? "" : "Once"),
                                   row.on ? "rings " + Fmt.until(row.alarm.next - Time.date.getTime()) : ""].filter(t => t).join(", ")
                        }
                        Toggle {
                            id: knob
                            anchors { right: parent.right; rightMargin: root.theme.px(15); verticalCenter: parent.verticalCenter }
                            on: row.on; name: tall.text + " " + half.text + " " + row.alarm.label
                            onToggled: root.flip(row.alarm)
                        }
                    }
                }
            }
        }
    }
    Words {
        visible: root.alarms.length === 0
        anchors { verticalCenter: parent.verticalCenter; verticalCenterOffset: -root.theme.px(60); horizontalCenter: parent.horizontalCenter }
        width: parent.width - 2 * root.theme.px(22); horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
        quiet: true
        text: ClockService.available ? "No alarms yet. They ring with this app closed, and on your watch too." : "The alarm service isn't running, so alarms can't ring."
    }
}
