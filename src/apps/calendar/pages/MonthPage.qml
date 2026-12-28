import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../../../services"
import "../calendar.js" as Cal

// A month of weeks, or one week over a card for each thing on its day. This week's line is the same one in both: it
// slides up to the top, and the cards come up under it.
AppPage {
    id: root
    property var app: null
    title: "Calendar"
    backable: false; large: false; fixed: true; bare: true
    readonly property bool week: root.app !== null && root.app.week
    readonly property int today: root.app ? root.app.today : 0
    // Ten years either way.
    readonly property int m0: Cal.monthOf(Cal.dayOf(Date.now())) - 120
    readonly property int m1: root.m0 + 240
    readonly property int d0: Cal.monday(Cal.firstOf(root.m0))
    readonly property int d1: Cal.monday(Cal.firstOf(root.m1 + 1)) + 6
    Connections { target: root.app ? root.app.pages : null; enabled: root.shown; function onSaying(text) { root.say(text, true) } }

    // 1 is a week. Caught half way, it turns round from there.
    property real lift: 0
    property real others: 1
    readonly property bool still: !up.running && !down.running
    onWeekChanged: {
        up.stop(); down.stop()
        if (root.week) { cards.active = true; root.others = 0; up.start() } else down.start()
    }
    Soft { id: up; target: root; property: "lift"; to: 1; duration: Motion.spatial(380) }
    ParallelAnimation {
        id: down
        Soft { target: root; property: "lift"; to: 0; duration: Motion.spatial(380) }
        Soft { target: root; property: "others"; to: 1; duration: Motion.spatial(320) }
    }
    function open(day) { root.app.show(day); root.app.week = true }

    middle: Item {
        id: whole
        anchors.fill: parent
        readonly property real side: root.theme.px(PhoneLook.edge) + root.theme.px(2)
        readonly property real lineY: root.theme.px(134)
        // The month's name, and what is under it: weeks or a month.
        Line {
            id: name
            readonly property string full: root.app ? Cal.month(root.app.month, root.today) : ""
            x: root.theme.px(PhoneLook.inset); y: root.theme.px(73) - height / 2
            size: PhoneLook.text.page; title: true; wrapMode: Text.NoWrap; opacity: 1 - root.noticed
            text: metrics.advanceWidth(full) <= ways.x - x - root.theme.px(14) || !root.app ? full : Cal.month(root.app.month, root.today, true)
            Accessible.role: Accessible.Heading; Accessible.name: full
            FontMetrics { id: metrics; font: name.font }
        }
        WordChoice {
            id: ways
            anchors { right: parent.right; rightMargin: root.theme.px(PhoneLook.inset) }
            y: name.y + name.baselineOffset - root.theme.px(24 + 6.5)
            words: [{ id: true, label: "Week" }, { id: false, label: "Month" }]
            at: root.week; opacity: 1 - root.noticed
            onChosen: id => { if (id && root.app.month !== Cal.monthOf(root.app.day)) root.app.show(Cal.firstOf(root.app.month)); root.app.week = id }
        }
        WeekHeads { x: whole.side; y: root.theme.px(101); width: parent.width - 2 * x; lit: Cal.weekday(root.today) }

        Pager {
            id: months
            x: whole.side; y: whole.lineY; width: parent.width - 2 * x; height: root.theme.px(6 * 84 + 2)
            visible: !(root.week && root.lift === 1)
            interactive: !root.week
            spacing: 2 * whole.side
            from: root.m0; to: root.m1; at: root.app ? root.app.month : root.m0
            onSwiped: at => root.app.month = at
            delegate: MonthGrid {
                required property int index
                width: months.width
                month: root.m0 + index; today: root.today
                bars: root.app ? root.app.bars : ({})
                held: root.app ? root.app.day : -1
                soft: root.week || root.lift > 0 ? root.app.day : -1
                lift: root.lift; others: root.others
                onChosen: day => root.open(day)
            }
        }
        Pager {
            id: weeks
            x: months.x; y: whole.lineY; width: months.width; height: root.theme.px(84) + 1
            visible: root.week && root.lift === 1
            spacing: 2 * whole.side
            from: 0; to: (root.d1 + 1 - root.d0) / 7 - 1; at: root.app ? (Cal.monday(root.app.day) - root.d0) / 7 : 0
            // The same weekday of the week it was swiped to.
            onSwiped: at => root.app.show(root.d0 + at * 7 + Cal.weekday(root.app.day))
            delegate: WeekRow {
                required property int index
                width: weeks.width
                start: root.d0 + index * 7; month: root.app ? root.app.month : -1; today: root.today; lit: root.today; soft: root.app ? root.app.day : -1; closed: true
                bars: root.app ? root.app.bars[start] || [] : []
                onChosen: day => root.app.show(day)
            }
        }
        // Made once a week has been asked for, and kept.
        Loader {
            id: cards
            active: false
            visible: root.week
            y: whole.lineY + root.theme.px(85) + Motion.travel(root.theme.px(120)) * (1 - root.lift); width: parent.width; height: parent.height - whole.lineY - root.theme.px(85)
            opacity: Math.min(1, root.lift * 1.6)
            sourceComponent: Pager {
                id: days
                clip: true
                from: root.d0; to: root.d1; at: root.app.day
                onSwiped: at => root.app.show(at)
                delegate: DayCards {
                    required property int index
                    width: days.width; height: days.height
                    app: root.app; day: root.d0 + index
                }
            }
        }
    }

    // Away from today there is a way back to it.
    readonly property bool away: root.app !== null && (root.week ? root.app.day !== root.today : root.app.month !== Cal.monthOf(root.today))
    bar: Item {
        id: foot
        width: parent.width; height: main.height
        readonly property real gap: root.theme.px(PhoneLook.gap)
        Round { id: list; name: "Calendars"; glyph: "calendars"; onTapped: root.app.go("CalendarsPage") }
        PillButton {
            id: main
            x: list.width + foot.gap; width: foot.width - 2 * (list.width + foot.gap) - now.room
            strong: true; glyph: "plus"; label: "New event"; onTapped: root.app.add()
        }
        Round {
            id: now
            property real room: root.away ? width + foot.gap : 0
            Behavior on room { Soft { duration: Motion.softRoom } }
            x: seek.x - room; z: -1; visible: room > 0; opacity: room / (width + foot.gap)
            name: "Today"; text: root.app ? Cal.parts(root.today).d : ""
            onTapped: root.app.show(root.today)
        }
        Round { id: seek; x: foot.width - width; name: "Search"; glyph: "search"; onTapped: root.app.go("SearchPage") }
    }
}
