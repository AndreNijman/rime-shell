import QtQuick
import "../../"
import "../../mobile"
import "../../services"
import "clock.js" as Fmt

// The alarms in a window with room, beside the timers and the stopwatch. AlarmsPhone.qml has them alone.
Item {
    id: root
    property var app: null
    readonly property ThemeSet theme: Phone.theme
    readonly property real edge: root.theme.px(20)

    ListView {
        id: list
        objectName: "alarms"
        anchors { fill: parent; leftMargin: root.theme.px(12); rightMargin: root.theme.px(12) }
        clip: true
        spacing: root.theme.px(8)
        boundsBehavior: Flickable.StopAtBounds
        model: ClockService.alarms
        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            readonly property bool on: modelData.next !== 0
            width: ListView.view.width; height: root.theme.px(92)
            radius: root.theme.px(26); color: Look.group
            Accessible.role: Accessible.Button
            Accessible.name: "Change the alarm at " + hour.text + " " + half.text
            Accessible.onPressAction: root.app.change(modelData)
            Rectangle { anchors.fill: parent; radius: row.radius; color: Look.ink; opacity: area.pressed ? 0.08 : area.containsMouse && Phone.desk ? 0.04 : 0 }
            activeFocusOnTab: Phone.desk; Keys.onReturnPressed: root.app.change(modelData); Keys.onSpacePressed: root.app.change(modelData)
            border.width: Phone.desk && activeFocus ? root.theme.px(2) : 0; border.color: Look.accent
            MouseArea { id: area; anchors.fill: parent; hoverEnabled: Phone.desk; onClicked: root.app.change(row.modelData) }
            Words {
                id: hour
                x: root.edge; y: root.theme.px(12)
                text: Fmt.time(row.modelData.hour, row.modelData.minute, Time.use24h); numbers: true; size: 34; quiet: !row.on
            }
            Words {
                id: half
                x: hour.x + hour.width + root.theme.px(6)
                y: hour.y + hour.baselineOffset - baselineOffset
                text: Fmt.meridiem(row.modelData.hour, Time.use24h); size: 15; quiet: true
            }
            Words {
                anchors { left: parent.left; leftMargin: root.edge; right: knob.left; bottom: parent.bottom; bottomMargin: root.theme.px(12) }
                quiet: true; size: 14
                text: [row.modelData.label, row.modelData.snoozed ? "Snoozed" : Fmt.days(row.modelData.days),
                       row.on ? Fmt.until(row.modelData.next - Time.date.getTime()) : ""].filter(t => t).join(", ")
            }
            Toggle {
                id: knob
                anchors { right: parent.right; rightMargin: root.theme.px(14); verticalCenter: parent.verticalCenter }
                on: row.on; name: hour.text + " " + half.text + " " + row.modelData.label
                onToggled: ClockService.setOn(row.modelData.id, !row.on)
            }
        }
    }
    Words {
        visible: list.count === 0
        anchors { bottom: parent.bottom; bottomMargin: parent.height / 2; horizontalCenter: parent.horizontalCenter }
        width: parent.width - 2 * Phone.edge; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
        quiet: true
        text: ClockService.available ? "No alarms yet. They ring with this app closed" + (Phone.desk ? "." : ", and on your watch too.")
                                     : "The alarm service isn't running, so alarms can't ring."
    }
}
