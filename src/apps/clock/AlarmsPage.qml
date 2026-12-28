import QtQuick
import "../../"
import "../../mobile"
import "../../services"
import "clock.js" as Fmt

Item {
    id: root
    property var app: null
    readonly property ThemeSet theme: Phone.theme
    readonly property bool wide: root.app !== null && root.app.wide

    ListView {
        id: list
        objectName: "alarms"
        anchors { fill: parent; leftMargin: root.theme.px(12); rightMargin: root.theme.px(12); bottomMargin: root.wide ? 0 : add.height + root.theme.px(20) }
        clip: true
        spacing: root.theme.px(8)
        boundsBehavior: Flickable.StopAtBounds
        model: ClockService.alarms
        // A few sit at the bottom, within reach.
        header: Item { width: 1; height: root.wide ? 0 : Math.max(0, list.height - list.count * (root.theme.px(88) + list.spacing)) }
        delegate: Rectangle {
            id: row
            required property var modelData
            readonly property bool on: modelData.next !== 0
            width: ListView.view.width; height: root.theme.px(88)
            radius: root.theme.px(24); color: Theme.surfaceRaised
            Accessible.role: Accessible.Button
            Accessible.name: "Change the alarm at " + hour.text + " " + half.text
            Accessible.onPressAction: root.app.change(modelData)
            Rectangle { anchors.fill: parent; radius: parent.radius; color: Theme.textPrimary; opacity: area.pressed ? 0.08 : area.containsMouse && Phone.desk ? 0.04 : 0 }
            activeFocusOnTab: Phone.desk; Keys.onReturnPressed: root.app.change(modelData); Keys.onSpacePressed: root.app.change(modelData)
            border.width: Phone.desk && activeFocus ? root.theme.px(2) : 0; border.color: Theme.active
            MouseArea { id: area; anchors.fill: parent; hoverEnabled: Phone.desk; onClicked: root.app.change(row.modelData) }
            Words {
                id: hour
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
                       row.on ? Fmt.until(row.modelData.next - Time.date.getTime()) : ""].filter(t => t).join(" · ")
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
        anchors { bottom: add.top; bottomMargin: root.wide ? parent.height / 2 : root.theme.px(28); horizontalCenter: parent.horizontalCenter }
        width: parent.width - 2 * Phone.edge; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
        quiet: true
        text: ClockService.available ? "No alarms yet. They ring with this app closed" + (Phone.desk ? "." : ", and on your watch too.")
                                     : "The alarm service isn't running, so alarms can't ring."
    }
    TouchButton {
        id: add
        visible: !root.wide
        anchors { bottom: parent.bottom; bottomMargin: root.theme.px(12); right: parent.right; rightMargin: root.theme.px(12) }
        width: root.theme.px(150); height: root.theme.px(60); radius: root.theme.px(22)
        enabled: ClockService.available
        glyph: "󰐕"; label: "Alarm"; name: "Add an alarm"; fill: Theme.active; ink: Theme.onAccent
        onTapped: root.app.add("alarm")
    }
}
