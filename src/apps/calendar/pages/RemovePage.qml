import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../../../services"
import "../calendar.js" as Cal

// Asks once, and says what goes.
AppPage {
    id: root
    property var app: null
    property string ref: ""
    property string name: ""
    property bool account: false
    property bool phone: false
    title: "Remove " + root.name + "?"
    Note { width: parent.width; topPadding: root.theme.px(12); size: PhoneLook.text.row
           text: root.phone ? "Its events are only on this phone, so they go for good." : root.account ? "Its calendars and their reminders leave this phone. Nothing changes in the account." : "It leaves this phone. Nothing changes where it comes from." }
    bar: Row {
        width: parent.width; spacing: root.theme.px(PhoneLook.gap)
        PillButton { width: (parent.width - parent.spacing) / 2; label: "Keep"; onTapped: root.back() }
        PillButton { width: (parent.width - parent.spacing) / 2; strong: true; label: "Remove"; onTapped: CalendarService.ask("remove_calendar", { id: root.ref }, (ok, m) => { if (ok) { root.app.home(); root.app.go("CalendarsPage") } else root.say(m.why, true) }) }
    }
}
