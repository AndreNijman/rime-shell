import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../../../services"
import "../calendar.js" as Cal

// The calendars there are, by the account they come from.
AppPage {
    id: root
    property var app: null
    title: "Calendars"
    readonly property var groups: {
        const all = CalendarService.calendars, out = [{ id: "", name: "On this phone", trouble: "", calendars: all.filter(c => c.account === "") }]
        for (const a of CalendarService.accounts) out.push({ id: a.id, name: a.name, trouble: a.trouble, calendars: all.filter(c => c.account === a.id) })
        return out.filter(g => g.id !== "" || g.calendars.length > 0)
    }
    Repeater {
        model: root.groups
        Column {
            id: group
            required property var modelData
            width: parent.width
            Section { width: parent.width; above: PhoneLook.section; text: group.modelData.name; action: group.modelData.id ? "Remove" : ""; onTapped: root.app.go("RemovePage", { ref: group.modelData.id, name: group.modelData.name, account: true }) }
            Note { width: parent.width; visible: text !== ""; text: group.modelData.trouble; bottomPadding: root.theme.px(8) }
            Item { width: 1; height: root.theme.px(8) }
            Repeater {
                id: list
                model: group.modelData.calendars
                RuledRow {
                    id: row
                    required property var modelData
                    required property int index
                    width: group.width; leads: true; under: index === list.count - 1
                    text: modelData.name; detail: modelData.trouble
                    end: !modelData.shown ? "Hidden" : modelData.id === CalendarService.preferred ? "New events" : ""
                    onTapped: root.app.go("CalendarPage", { ref: modelData.id })
                }
            }
            Note { width: parent.width; visible: group.modelData.calendars.length === 0; text: "Looking for its calendars" }
        }
    }
    Item { width: 1; height: root.theme.px(24) }
    bar: PillButton { width: parent.width; strong: true; glyph: "plus"; label: "Add a calendar"; onTapped: root.app.go("AddPage") }
}
