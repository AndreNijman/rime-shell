import QtQuick
import "../../"
import "../../mobile"
import "../../services"
import "clock.js" as Fmt

Item {
    id: root
    property var app: null
    readonly property ThemeSet theme: Phone.theme
    readonly property real side: root.theme.px(root.wide ? 12 : 16)
    readonly property bool wide: root.app !== null && root.app.wide

    ListView {
        id: list
        objectName: "alarms"
        anchors { fill: parent; leftMargin: root.side; rightMargin: root.side; bottomMargin: root.wide ? 0 : add.height + root.theme.px(12) }
        clip: true
        // Cards on their own beside the others, one group on a phone.
        spacing: root.wide ? root.theme.px(8) : 0
        boundsBehavior: Flickable.StopAtBounds
        model: ClockService.alarms
        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            readonly property real first: root.wide || index === 0 ? root.theme.px(26) : 0
            readonly property real last: root.wide || index === list.count - 1 ? root.theme.px(26) : 0
            readonly property bool on: modelData.next !== 0
            width: ListView.view.width; height: root.theme.px(92)
            topLeftRadius: first; topRightRadius: first; bottomLeftRadius: last; bottomRightRadius: last; color: Look.group
            Accessible.role: Accessible.Button
            Accessible.name: "Change the alarm at " + hour.text + " " + half.text
            Accessible.onPressAction: root.app.change(modelData)
            Rectangle { visible: row.last === 0; x: root.theme.px(20); anchors.bottom: parent.bottom; width: parent.width - x; height: 1; color: Look.divider }
            Rectangle { anchors.fill: parent; topLeftRadius: row.first; topRightRadius: row.first; bottomLeftRadius: row.last; bottomRightRadius: row.last; color: Look.ink; opacity: area.pressed ? 0.08 : area.containsMouse && Phone.desk ? 0.04 : 0 }
            activeFocusOnTab: Phone.desk; Keys.onReturnPressed: root.app.change(modelData); Keys.onSpacePressed: root.app.change(modelData)
            border.width: Phone.desk && activeFocus ? root.theme.px(2) : 0; border.color: Look.accent
            MouseArea { id: area; anchors.fill: parent; hoverEnabled: Phone.desk; onClicked: root.app.change(row.modelData) }
            TallDigits {
                visible: !Phone.desk
                x: root.theme.px(20); y: root.theme.px(14); height: root.theme.px(40)
                text: hour.text; ink: row.on ? Look.ink : Look.second; after: ink
            }
            Words {
                id: hour
                opacity: Phone.desk ? 1 : 0             // still what the rest of the row stands by
                x: root.theme.px(20); y: root.theme.px(12)
                text: Fmt.time(row.modelData.hour, row.modelData.minute, Time.use24h); numbers: true; size: 34; quiet: !row.on
            }
            Words {
                id: half
                anchors { left: hour.right; leftMargin: root.theme.px(6); baseline: hour.baseline }
                text: Fmt.meridiem(row.modelData.hour, Time.use24h); size: 15; quiet: true
            }
            Words {
                anchors { left: hour.left; right: knob.left; bottom: parent.bottom; bottomMargin: root.theme.px(12) }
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
    TouchButton {
        id: add
        visible: !root.wide
        anchors { bottom: parent.bottom; left: parent.left; right: parent.right; leftMargin: root.side; rightMargin: root.side }
        height: root.theme.px(52)
        enabled: ClockService.available
        glyph: "󰐕"; label: "New alarm"; name: "Add an alarm"; fill: Look.accent; ink: Look.accentInk
        onTapped: root.app.add("alarm")
    }
}
