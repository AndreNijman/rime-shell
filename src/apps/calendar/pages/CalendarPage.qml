import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../../../services"
import "../calendar.js" as Cal

AppPage {
    id: root
    property var app: null
    property string ref: ""
    readonly property var c: CalendarService.calendar(root.ref)
    title: root.c ? root.c.name : ""
    subtitle: root.c ? root.c.accountName || ({ phone: "On this phone", birthdays: "From your contacts", link: "From a link, to read only" })[root.c.kind] || "" : ""
    Item { width: 1; height: root.theme.px(14) }
    RuledRow {
        width: parent.width
        WordChoice { anchors.verticalCenter: parent.verticalCenter; at: root.c !== null && root.c.shown; words: [{ id: true, label: "Shown" }, { id: false, label: "Hidden, no reminders" }]; onChosen: id => CalendarService.ask("show", { id: root.ref, on: id }, (ok, m) => { if (!ok) root.say(m.why, true) }) }
    }
    RuledRow {
        width: parent.width; under: true; visible: root.c !== null && root.c.writable
        readonly property bool here: root.c !== null && CalendarService.preferred === root.c.id
        text: here ? "New events go here" : "Use for new events"; leads: !here; opens: false
        onTapped: CalendarService.ask("prefer", { id: root.ref }, (ok, m) => { if (!ok) root.say(m.why, true) })
        Symbol { visible: parent.parent.here; anchors { right: parent.right; verticalCenter: parent.verticalCenter } glyph: "check" }
    }
    bar: PillButton { visible: root.c !== null && root.c.removable; width: parent.width; label: "Remove this calendar"; onTapped: root.app.go("RemovePage", { ref: root.ref, name: root.c.name, phone: root.c.kind === "phone" }) }
}
