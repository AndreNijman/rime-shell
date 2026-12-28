import QtQuick
import "../kit"
import "../../"
import "../../mobile"
import "../../services"
import "calendar.js" as Cal

// Rime Calendar: the month, a week with its days, and making and changing what is on. The calendars are rime-calendar's
// (CalendarService).
FocusScope {
    id: app

    // Whether a person is looking at the app. Nothing here keeps time otherwise.
    property bool inFront: true
    onInFrontChanged: if (inFront) { app.look(); CalendarService.ask("refresh") }

    property real now: Date.now()
    readonly property int today: Cal.dayOf(app.now)
    property int day: Cal.dayOf(Date.now())         // the one a week is open at, and a new event is for
    property bool week: false
    property int month: Cal.monthOf(app.day)        // the one on the screen
    property var draft: null                        // the event being set up (EditPage), while its other pages are open

    readonly property var next: Cal.next(CalendarService.soon, app.now)
    readonly property string nextId: app.next ? app.next.id : ""
    readonly property var bars: Cal.bars(CalendarService.events, app.shade, app.nextId, app.today, 4)
    // A calendar's bars are ink, second or outline, by its place in the list.
    readonly property var _shades: { const out = ({}); CalendarService.calendars.forEach((c, i) => out[c.id] = i % 3); return out }
    function shade(e) { return app._shades[e.calendar] ?? 0 }

    // One look at the time when something starts or ends, or a day does.
    function look() {
        const was = app.today
        app.now = Date.now()
        if (app.day === was && app.today !== was) app.day = app.today
        turn.interval = Math.min(Math.max(1000, Cal.turns(CalendarService.soon, app.now) - app.now + 200), 86400000)
    }
    Timer { id: turn; running: app.inFront; interval: 60000; onTriggered: { app.look(); restart() } }
    Connections { target: CalendarService; function onSoonChanged() { app.look() } }

    // The month and the ones beside it, so that a swipe finds them there.
    function _watch() { CalendarService.watch(Cal.at(Cal.monday(Cal.firstOf(app.month - 1))), Cal.at(Cal.firstOf(app.month + 2) + 7)) }
    onMonthChanged: Qt.callLater(app._watch)

    Component.onCompleted: { app._watch(); app.look(); stack.reset("MonthPage"); CalendarService.isApp() }

    Connections {
        target: CalendarService
        function onOpened(id, offer) {
            if (id) { stack.home(); stack.go("EventPage", { ref: id }) }
            else if (offer && offer.why) stack.say(offer.why)
            else if (offer) { stack.home(); stack.go("OfferPage", { offer: offer }) }
        }
    }

    PageStack {
        id: stack
        anchors.fill: parent
        focus: true
        folder: "../calendar/pages"
        owner: app
        inFront: app.inFront
        // From a week, back is the month.
        onBottomed: app.week = false
        // On whichever page is in front.
        signal saying(string text)
        function say(text) { stack.saying(text) }
    }
    readonly property alias pages: stack
    function go(name, args) { stack.go(name, args) }
    function back() { return stack.back() }
    function home() { stack.rest(); stack.home() }
    function rest() { stack.rest() }
    function where(name) { return stack.where(name) }

    function show(day) { app.day = day; app.month = Cal.monthOf(day) }
    function set(more) { app.draft = Object.assign({}, app.draft, more) }
    function add() {
        // A month with no day chosen in it begins on its first.
        const n = app.week || app.month === Cal.monthOf(app.today) ? (app.week ? app.day : app.today) : Cal.firstOf(app.month)
        app.draft = Cal.fresh(n, Date.now(), app.target())
        app.go("EditPage")
    }
    function change(event) { app.draft = Cal.draft(event); app.go("EditPage") }
    // Where a new event goes.
    function target() {
        const can = CalendarService.calendars.filter(c => c.writable)
        return (can.find(c => c.id === CalendarService.preferred) || can[0] || { id: "system-calendar" }).id
    }

    // For the test and for a person asking: where the app is.
    function status() {
        const f = app.Window.activeFocusItem
        return { typing: f !== null && f.inputMethodHints !== undefined, pages: stack.names(), moving: stack.moving(), front: app.inFront, width: app.width, height: app.height,
                 week: app.week, day: app.day - app.today, month: app.month - Cal.monthOf(app.today), next: app.next ? app.next.title : "", available: CalendarService.available,
                 events: CalendarService.events.length, draft: app.draft }
    }
}
