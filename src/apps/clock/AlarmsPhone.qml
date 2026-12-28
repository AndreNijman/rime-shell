import QtQuick
import "../../"
import "../../mobile"
import "../../services"
import "clock.js" as Fmt

// The phone's alarms: the next one to ring as the page's coloured block, the others as rows in a card under it.
Item {
    id: root
    property var app: null
    readonly property ThemeSet theme: Phone.theme
    // Switched off in the block, an alarm stays there while the page is open: a second tap turns the same one back on.
    property string held: ""
    readonly property var front: ClockService.alarms.find(a => a.id === root.held)
                              ?? ClockService.alarms.filter(a => a.next > 0).sort((a, b) => a.next - b.next)[0] ?? null
    readonly property var others: ClockService.alarms.filter(a => a.id !== root.front?.id)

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

            Rectangle {
                id: block
                visible: root.front !== null
                readonly property var of: root.front ?? ({ hour: 0, minute: 0, days: 0, label: "", next: 0 })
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

            Rectangle {
                visible: root.others.length > 0
                width: parent.width; height: rows.height + 2 * rows.y
                radius: root.theme.px(30); color: Look.group
                Column {
                    id: rows
                    y: root.theme.px(3); width: parent.width
                    Repeater {
                        model: root.others
                        Rectangle {
                            id: row
                            required property var modelData
                            required property int index
                            readonly property bool on: modelData.next !== 0
                            width: rows.width; height: root.theme.px(120)
                            radius: root.theme.px(27); color: "transparent"
                            activeFocusOnTab: Phone.desk; Keys.onReturnPressed: root.app.change(modelData); Keys.onSpacePressed: root.app.change(modelData)
                            border.width: Phone.desk && activeFocus ? root.theme.px(2) : 0; border.color: Look.accent
                            Accessible.role: Accessible.Button
                            Accessible.name: "Change the alarm at " + tall.text + " " + half.text
                            Accessible.onPressAction: root.app.change(modelData)
                            Rectangle { visible: row.index > 0; x: root.theme.px(20); width: parent.width - 2 * x; height: 1; color: Look.divider }
                            Rectangle { anchors { fill: parent; margins: root.theme.px(3) } radius: root.theme.px(27); color: Look.ink; opacity: area.pressed ? 0.08 : 0 }
                            MouseArea { id: area; anchors.fill: parent; onClicked: root.app.change(row.modelData) }
                            Digits { id: tall; x: root.theme.px(20); y: root.theme.px(17); height: root.theme.px(62); text: root.clock(row.modelData) }
                            Words { id: half; x: tall.x + tall.width + root.theme.px(8); y: tall.y + tall.height - baselineOffset; text: root.half(row.modelData); quiet: true }
                            Words {
                                anchors { left: parent.left; leftMargin: tall.x; right: knob.left; bottom: parent.bottom; bottomMargin: root.theme.px(14) }
                                quiet: true
                                text: [row.modelData.label, row.modelData.snoozed ? "Snoozed" : Fmt.days(row.modelData.days) || (row.modelData.label ? "" : "Once"),
                                       row.on ? "rings " + Fmt.until(row.modelData.next - Time.date.getTime()) : ""].filter(t => t).join(", ")
                            }
                            Toggle {
                                id: knob
                                anchors { right: parent.right; rightMargin: root.theme.px(15); verticalCenter: parent.verticalCenter }
                                on: row.on; name: tall.text + " " + half.text + " " + row.modelData.label
                                onToggled: root.flip(row.modelData)
                            }
                        }
                    }
                }
            }
        }
    }
    Words {
        visible: ClockService.alarms.length === 0
        anchors { verticalCenter: parent.verticalCenter; verticalCenterOffset: -root.theme.px(60); horizontalCenter: parent.horizontalCenter }
        width: parent.width - 2 * root.theme.px(22); horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
        quiet: true
        text: ClockService.available ? "No alarms yet. They ring with this app closed, and on your watch too." : "The alarm service isn't running, so alarms can't ring."
    }
}
