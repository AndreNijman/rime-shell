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
    readonly property real side: root.wide ? root.theme.px(12) : 0
    readonly property real edge: root.theme.px(root.wide ? 20 : 22)

    // Cards beside the timers and the stopwatch; rows straight on the page where the alarms are all there is.
    ListView {
        id: list
        objectName: "alarms"
        anchors { fill: parent; leftMargin: root.side; rightMargin: root.side; bottomMargin: root.wide ? 0 : add.height + 2 * root.theme.px(16) }
        clip: true
        spacing: root.wide ? root.theme.px(8) : 0
        boundsBehavior: Flickable.StopAtBounds
        model: ClockService.alarms
        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            readonly property bool on: modelData.next !== 0
            readonly property bool drawn: !Phone.desk
            width: ListView.view.width; height: root.theme.px(root.wide ? 92 : 118)
            radius: root.wide ? root.theme.px(PhoneLook.corner.group) : 0; color: root.wide ? Look.group : "transparent"
            Accessible.role: Accessible.Button
            Accessible.name: "Change the alarm at " + hour.text + " " + half.text
            Accessible.onPressAction: root.app.change(modelData)
            Rectangle { visible: !root.wide && row.index < list.count - 1; x: root.edge; anchors.bottom: parent.bottom; width: parent.width - 2 * x; height: 1; color: Look.divider }
            Rectangle { anchors.fill: parent; radius: row.radius; color: Look.ink; opacity: area.pressed ? 0.08 : area.containsMouse && Phone.desk ? 0.04 : 0 }
            activeFocusOnTab: Phone.desk; Keys.onReturnPressed: root.app.change(modelData); Keys.onSpacePressed: root.app.change(modelData)
            border.width: Phone.desk && activeFocus ? root.theme.px(2) : 0; border.color: Look.accent
            MouseArea { id: area; anchors.fill: parent; hoverEnabled: Phone.desk; onClicked: root.app.change(row.modelData) }
            Digits {
                id: tall
                visible: row.drawn
                x: root.edge; y: root.theme.px(16); height: root.theme.px(62)
                text: hour.text; ink: row.on ? Look.ink : Look.second; after: ink
            }
            Words {
                id: hour
                visible: !row.drawn
                x: root.edge; y: root.theme.px(root.wide ? 12 : 22)
                text: Fmt.time(row.modelData.hour, row.modelData.minute, Time.use24h); numbers: true; size: 34; quiet: !row.on
            }
            Words {
                id: half
                x: root.theme.px(row.drawn ? 8 : 6) + (row.drawn ? tall.x + tall.width : hour.x + hour.width)
                y: row.drawn ? tall.y + tall.height - baselineOffset : hour.y + hour.baselineOffset - baselineOffset
                text: Fmt.meridiem(row.modelData.hour, Time.use24h); size: 15; quiet: true
            }
            Words {
                anchors { left: parent.left; leftMargin: root.edge; right: knob.left; bottom: parent.bottom; bottomMargin: root.theme.px(12) }
                quiet: true; size: 14
                text: [row.modelData.label, row.modelData.snoozed ? "Snoozed" : Fmt.days(row.modelData.days),
                       row.on ? (root.wide ? "" : "rings ") + Fmt.until(row.modelData.next - Time.date.getTime()) : ""].filter(t => t).join(", ")
            }
            Toggle {
                id: knob
                // The room around it reaches past the edge that its track stands on.
                anchors { right: parent.right; rightMargin: root.wide ? root.theme.px(14) : root.edge - root.theme.px(6); verticalCenter: parent.verticalCenter }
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
    Press {
        id: add
        visible: !root.wide
        anchors { bottom: parent.bottom; left: parent.left; right: parent.right; margins: root.theme.px(16) }
        enabled: ClockService.available
        main: true; glyph: "󰐕"; label: "New alarm"; name: "Add an alarm"
        onTapped: root.app.add("alarm")
    }
}
