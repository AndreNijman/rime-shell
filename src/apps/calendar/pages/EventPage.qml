import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../../../services"
import "../calendar.js" as Cal

// What is known of one event, and what can be done with it.
AppPage {
    id: root
    property var app: null
    property string ref: ""             // its id
    property var brief: null            // what the list it was tapped in knew
    property var event: null
    property bool removing: false
    property string which: "this"       // of a series
    readonly property var e: root.event || root.brief || { title: "", start: 0, end: 0, allDay: true, calendar: "", place: "", answer: "" }
    readonly property bool ready: root.event !== null
    readonly property bool invited: root.e.answer !== ""        // by somebody else, whose it is to change
    readonly property var calendar: CalendarService.calendar(root.e.calendar)
    title: root.e.title || (root.e.start ? "Untitled" : "")

    function load() {
        CalendarService.ask("event", { id: root.ref }, (ok, m) => {
            if (ok) { root.event = m.event; root.app.show(Cal.first(m.event)) }
            else if (root.shown) { root.back(); if (!root.ready) root.app.pages.say(m.why) }
        })
    }
    onAppChanged: root.load()
    Connections { target: CalendarService; enabled: root.shown; function onEventsChanged() { root.load() } }

    function remove() {
        CalendarService.ask("remove", { id: root.ref, which: root.e.series ? root.which : "all" }, (ok, m) => { if (ok) root.back(); else { root.removing = false; root.say(m.why, true) } })
    }
    function answer(a) {
        if (a === root.e.answer) return
        // At once here; the organiser's server is told in its own time.
        root.event = Object.assign({}, root.event, { answer: a })
        CalendarService.ask("answer", { id: root.ref, answer: a, which: root.e.series ? "all" : "this" }, (ok, m) => { if (!ok) { root.say(m.why, true); root.load() } })
    }
    readonly property var said: ({ yes: "Going", maybe: "Maybe", no: "Not going", none: "No answer" })

    Item { width: 1; height: root.theme.px(14) }
    RuledRow {
        width: parent.width; visible: root.e.start > 0
        text: root.e.start > 0 ? Cal.days(root.e, root.app ? root.app.today : 0) : ""
        detail: root.e.cancelled ? "Cancelled" : root.e.start > 0 ? Cal.hours(root.e, Time.use24h) : ""
    }
    RuledRow {
        width: parent.width; visible: root.ready && root.e.answer !== ""
        WordChoice { anchors.verticalCenter: parent.verticalCenter; at: root.e.answer; asks: root.e.answer === "none"; words: [{ id: "yes", label: "Going" }, { id: "maybe", label: "Maybe" }, { id: "no", label: "Not going" }]; onChosen: id => root.answer(id) }
    }
    RuledRow { width: parent.width; visible: root.e.place !== ""; text: root.e.place; leads: true; end: "Map"; onTapped: Qt.openUrlExternally("geo:0,0?q=" + encodeURIComponent(root.e.place)) }
    RuledRow { width: parent.width; visible: root.ready && !!root.e.link; text: root.ready ? (root.e.link || "").replace(/^https?:\/\//, "").replace(/\/.*/, "") : ""; end: "Open"; leads: true
               onTapped: if (/^https?:\/\//.test(root.e.link)) Qt.openUrlExternally(root.e.link) }
    RuledRow { width: parent.width; visible: root.ready && text !== ""; text: root.ready ? Cal.repeat(root.e, root.app.today) : "" }
    RuledRow {
        width: parent.width; visible: root.ready && text !== ""
        text: !root.ready ? "" : root.e.reminders.map(m => Cal.remind(m, root.e.allDay, Time.use24h)).concat(root.e.otherReminders ? [root.e.otherReminders + (root.e.otherReminders === 1 ? " other reminder" : " other reminders")] : []).join("\n")
        end: "Reminder"
    }
    Repeater {
        model: root.ready ? root.e.guests : []
        RuledRow { required property var modelData; required property int index; width: parent.width; tall: 60; size: PhoneLook.text.row; text: modelData.name; end: (modelData.address === root.e.organiser ? "Organiser, " : "") + root.said[modelData.answer].toLowerCase() }
    }
    RuledRow { width: parent.width; visible: root.ready && !!root.e.notes; size: PhoneLook.text.row; text: root.ready ? root.e.notes || "" : "" }
    RuledRow { width: parent.width; visible: root.calendar !== null; under: true; text: root.calendar ? root.calendar.name : ""; end: root.calendar ? root.calendar.accountName : "" }
    Item { width: 1; height: root.theme.px(20) }

    bar: Column {
        width: parent.width; spacing: root.theme.px(6)
        visible: root.ready && root.e.writable
        WordChoice {
            visible: root.removing && root.e.series; x: root.theme.px(10)
            at: root.which; words: [{ id: "this", label: "This one" }, { id: "later", label: "And later" }, { id: "all", label: "All of them" }]; onChosen: id => root.which = id
        }
        Row {
            width: parent.width; spacing: root.theme.px(PhoneLook.gap)
            PillButton { width: root.invited && !root.removing ? parent.width : (parent.width - parent.spacing) / 2; outlined: root.invited && !root.removing; label: root.removing ? "Keep" : root.invited ? "Remove" : "Delete"; onTapped: root.removing = !root.removing }
            PillButton { width: (parent.width - parent.spacing) / 2; visible: root.removing || !root.invited; strong: true; label: !root.removing ? "Change" : root.invited ? "Remove" : "Delete"; name: root.removing ? "Delete it" : "Change"; onTapped: if (root.removing) root.remove(); else root.app.change(root.event) }
        }
    }
}
