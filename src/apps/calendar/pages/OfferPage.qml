import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../../../services"
import "../calendar.js" as Cal

// What a calendar file holds, before it goes into a calendar.
AppPage {
    id: root
    property var app: null
    property var offer: ({ events: [], count: 0, path: "" })
    property string to: root.app ? root.app.target() : ""
    readonly property var calendar: CalendarService.calendar(root.to)
    title: root.offer.count === 1 ? "1 event" : root.offer.count + " events"
    Item { width: 1; height: root.theme.px(14) }
    Repeater {
        id: all
        model: root.offer.events
        RuledRow {
            required property var modelData
            required property int index
            width: parent.width; under: index === all.count - 1
            text: modelData.title || "Untitled"
            detail: root.app ? [Cal.days(modelData, root.app.today), Cal.when(modelData, Cal.first(modelData), Time.use24h), modelData.place].filter(w => w).join(", ") : ""
        }
    }
    Item { width: 1; height: root.theme.px(20) }
    // The next calendar at each tap: there are seldom more than a few.
    readonly property var can: CalendarService.calendars.filter(c => c.writable)
    bar: Column {
        width: parent.width; spacing: root.theme.px(4)
        PillButton { visible: root.can.length > 1; anchors.horizontalCenter: parent.horizontalCenter; plain: true; label: "Into " + (root.calendar ? root.calendar.name : ""); onTapped: root.to = root.can[(root.can.findIndex(c => c.id === root.to) + 1) % root.can.length].id }
        PillButton {
            width: parent.width; strong: true; enabled: root.calendar !== null; label: "Add to " + (root.calendar && root.can.length < 2 ? root.calendar.name : "calendar"); name: "Add"
            onTapped: CalendarService.ask("take", { path: root.offer.path, calendar: root.to }, (ok, m) => { if (!ok) { root.say(m.why, true); return } if (root.offer.events.length) root.app.show(Cal.first(root.offer.events[0])); root.app.week = true; root.app.home() })
        }
    }
}
