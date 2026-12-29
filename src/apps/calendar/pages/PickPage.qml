import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../../../services"
import "../calendar.js" as Cal

// Which calendar an event is in.
AppPage {
    id: root
    property var app: null
    title: "Calendar"
    Item { width: 1; height: root.theme.px(14) }
    Repeater {
        id: all
        model: CalendarService.calendars.filter(c => c.writable)
        RuledRow {
            required property var modelData
            required property int index
            width: parent.width; leads: true; opens: false; under: index === all.count - 1
            text: modelData.name; detail: modelData.accountName
            onTapped: { root.app.set({ calendar: modelData.id }); root.back() }
            Symbol { visible: root.app !== null && root.app.draft.calendar === parent.parent.modelData.id; anchors { right: parent.right; verticalCenter: parent.verticalCenter } glyph: "check" }
        }
    }
}
