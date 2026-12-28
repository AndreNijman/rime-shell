import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../../../services"
import "../calendar.js" as Cal

// A new event, or a changed one: its name large, its time in Rime's tall digits, and a ruled row for each thing to choose.
// What is chosen is kept in the app's draft, which the pages opened from here change.
AppPage {
    id: root
    property var app: null
    property bool saving: false
    large: false
    title: root.app && root.app.draft ? (root.app.draft.id ? "Change event" : "New event") : ""
    readonly property var d: root.app && root.app.draft ? root.app.draft : Cal.fresh(0, 0, "")
    readonly property int today: root.app ? root.app.today : 0
    readonly property var calendar: CalendarService.calendar(root.d.calendar)
    property var was: null
    onAppChanged: {
        root.was = root.app.draft
        name.text = root.was.title; place.text = root.was.place; notes.text = root.was.notes
        if (!root.was.id) name.input.forceActiveFocus()
    }
    function set(more) { root.app.set(more) }

    function save() {
        if (root.saving) return
        root.saving = true
        const d = root.d, m = { calendar: d.calendar, title: name.text, place: place.text, notes: notes.text, start: d.start, end: d.end, allDay: d.allDay, repeat: d.repeat, until: d.until }
        if (d.id) { m.id = d.id; m.which = d.which }
        // Untouched, they stay as whoever set them made them.
        if (!d.id || String(d.reminders) !== String(root.was.reminders)) m.reminders = d.reminders
        CalendarService.ask("save", m, (ok, a) => {
            root.saving = false
            if (!ok) { root.say(a.why, true); return }
            root.app.show(Cal.first(d))
            root.app.home()
        })
    }

    Item { width: 1; height: root.theme.px(10) }
    Entry { id: name; width: parent.width; hint: root.title; name: "Name"; size: PhoneLook.text.page; weight: 600; onAccepted: root.app.rest() }
    // The time it starts, as the alarm page has its time.
    Item {
        id: clock
        readonly property string words: Cal.clock(root.d.start, Time.use24h)
        width: parent.width; height: visible ? digits.y + digits.height + root.theme.px(26) : root.theme.px(14); visible: !root.d.allDay
        Accessible.role: Accessible.Button; Accessible.name: "Starts at " + words; Accessible.onPressAction: root.app.go("TimePage", { what: "start" })
        TallDigits {
            id: digits
            y: root.theme.px(26); height: root.theme.px(124)
            wide: height * 0.44; stroke: height * 0.098; gap: height * 0.07
            text: { const t = new Date(root.d.start), m = String(t.getMinutes()).padStart(2, "0"); return Time.use24h ? String(t.getHours()).padStart(2, "0") + ":" + m : (t.getHours() % 12 || 12) + ":" + m }
            ink: PhoneLook.pageInk; after: PhoneLook.pageInk
        }
        Line {
            visible: !Time.use24h
            anchors { left: digits.right; leftMargin: root.theme.px(12); bottom: digits.bottom }
            text: clock.words.slice(-2); size: PhoneLook.text.card; weight: 500; quiet: true
        }
        MouseArea { width: parent.width; height: parent.height; onClicked: root.app.go("TimePage", { what: "start" }) }
    }
    Item { width: 1; height: root.theme.px(14); visible: root.d.allDay }
    RuledRow {
        width: parent.width
        WordChoice { anchors.verticalCenter: parent.verticalCenter; at: root.d.allDay; words: [{ id: false, label: "At a time" }, { id: true, label: "All day" }]; onChosen: id => root.set(Cal.allDay(root.d, id, Date.now())) }
    }
    RuledRow {
        readonly property bool several: Cal.last(root.d) > Cal.first(root.d)
        width: parent.width; leads: true
        text: several ? Cal.date(Cal.first(root.d), root.today, true) + " to " + Cal.date(Cal.last(root.d), root.today, true) : Cal.date(Cal.first(root.d), root.today)
        end: { const n = Cal.near(Cal.first(root.d), root.today); return several || n.indexOf(" ") > 0 ? "" : n }
        onTapped: root.app.go("DayPage", { what: "start" })
    }
    RuledRow {
        id: long
        width: parent.width; visible: !root.d.allDay
        WordChoice {
            anchors.verticalCenter: parent.verticalCenter
            at: Cal.lengthOf(root.d)
            words: Cal.LENGTHS.map(l => ({ id: l[0], label: l[1] })).concat([{ id: "other", label: "Until " + Cal.clock(root.d.end, Time.use24h) }])
            onChosen: id => { if (id === "other") root.app.go("TimePage", { what: "end" }); else root.set({ end: root.d.start + id * Cal.MIN }) }
        }
    }
    RuledRow {
        id: again
        // One of a series keeps to itself.
        width: parent.width; visible: root.d.which !== "this" || !root.d.id
        readonly property var few: ["", "daily", "weekly"]
        WordChoice {
            anchors.verticalCenter: parent.verticalCenter
            at: again.few.includes(root.d.repeat) && !root.d.until ? root.d.repeat : "more"
            words: [{ id: "", label: "Once" }, { id: "daily", label: "Daily" }, { id: "weekly", label: "Weekly" },
                    { id: "more", label: at !== "more" ? "More" : root.d.repeat === "custom" ? "As set" : ({ daily: "Daily", weekly: "Weekly", weekdays: "Weekdays", fortnightly: "Two weeks", monthly: "Monthly", yearly: "Yearly" })[root.d.repeat] + (root.d.until ? ", ends" : ""), name: "Other repeats" }]
            onChosen: id => { if (id === "more") root.app.go("RepeatPage"); else root.set({ repeat: id, until: "" }) }
        }
    }
    RuledRow {
        width: parent.width
        WordChoice {
            anchors.verticalCenter: parent.verticalCenter; size: root.d.allDay ? 17 : 19
            at: Cal.remindOf(root.d); words: Cal.reminds(root.d, Time.use24h)
            onChosen: id => root.set({ reminders: id === "set" ? root.d.reminders : id === -1e9 ? [] : [id] })
        }
        Symbol { anchors { right: parent.right; verticalCenter: parent.verticalCenter } glyph: "bell"; size: 20; color: PhoneLook.pageSecond }
    }
    RuledRow { width: parent.width; Entry { id: place; anchors.verticalCenter: parent.verticalCenter; width: parent.width; hint: "Place"; onAccepted: root.app.rest() } }
    RuledRow {
        width: parent.width; tall: Math.max(76, (notes.implicitHeight / root.theme.px(1)) + 28)
        Entry { id: notes; anchors.verticalCenter: parent.verticalCenter; width: parent.width; hint: "Notes"; many: true }
    }
    RuledRow { width: parent.width; under: true; leads: true; text: root.calendar ? root.calendar.name : "Calendar"; end: root.calendar ? root.calendar.accountName : ""; onTapped: root.app.go("PickPage") }
    Item { width: 1; height: root.theme.px(24) }

    bar: Column {
        width: parent.width; spacing: root.theme.px(6)
        WordChoice {
            visible: root.d.series; x: root.theme.px(10)
            at: root.d.which; words: [{ id: "this", label: "This one" }, { id: "later", label: "And later" }, { id: "all", label: "All of them" }]
            onChosen: id => root.set({ which: id })
        }
        PillButton { width: parent.width; strong: true; enabled: !root.saving && root.calendar !== null; label: "Save"; onTapped: root.save() }
    }
}
