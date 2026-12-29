import QtQuick
import "../kit"
import "../../"
import "../../mobile"
import "../../services"
import "calendar.js" as Cal

// What is on in a day, a card for each.
Flickable {
    id: root
    property var app: null
    property int day: 0
    readonly property var events: Cal.on(CalendarService.events, root.day)
    onDayChanged: root.contentY = 0
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    interactive: contentHeight > height
    contentHeight: column.height + Phone.theme.px(14 + 12)
    Column {
        id: column
        x: Phone.theme.px(PhoneLook.edge); y: Phone.theme.px(14); width: root.width - 2 * x
        spacing: Phone.theme.px(PhoneLook.gap)
        Repeater {
            model: root.events
            EventCard {
                required property var modelData
                width: column.width; event: modelData; day: root.day
                next: modelData.id === root.app.nextId; over: modelData.end <= root.app.now
                onTapped: root.app.go("EventPage", { ref: modelData.id, brief: modelData })
            }
        }
        Line {
            visible: root.events.length === 0
            x: Phone.theme.px(PhoneLook.inset - PhoneLook.edge); width: parent.width - 2 * x; topPadding: Phone.theme.px(8)
            text: CalendarService.available ? "Nothing on" : "The calendar service isn't running"; quiet: true; size: PhoneLook.text.row
        }
        PillButton { visible: !CalendarService.available; x: Phone.theme.px(PhoneLook.inset - PhoneLook.edge); outlined: true; label: "Start it"; onTapped: CalendarService.start() }
    }
}
