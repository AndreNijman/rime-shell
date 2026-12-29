import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../../../services"
import "../calendar.js" as Cal

// The day it starts or ends on, or the last day it repeats.
AppPage {
    id: root
    property var app: null
    property string what: "start"
    readonly property var d: root.app ? root.app.draft : null
    readonly property int today: root.app ? root.app.today : 0
    readonly property int chosen: !root.d ? -1 : root.what === "until" ? root._until : root.what === "end" ? Cal.last(root.d) : Cal.first(root.d)
    readonly property int _until: { const u = (root.d && root.d.until || "").split("-").map(Number); return u.length === 3 ? Cal.number(u[0], u[1] - 1, u[2]) : -1 }
    readonly property int m0: Cal.monthOf(Cal.dayOf(Date.now())) - 120
    property int month: root.m0 + 120
    title: "Day"
    fixed: true; large: false; bare: false
    onAppChanged: Qt.callLater(root.turn)
    function turn() { root.month = Cal.monthOf(root.chosen >= 0 ? root.chosen : Cal.first(root.d)) }
    function choose(n) {
        if (root.what === "until") { const p = Cal.parts(n); root.app.set({ until: p.y + "-" + String(p.m + 1).padStart(2, "0") + "-" + String(p.d).padStart(2, "0") }) }
        else root.app.set(root.what === "end" ? Cal.endDay(root.d, n) : Cal.onDay(root.d, n))
    }
    middle: Item {
        id: whole
        anchors.fill: parent
        readonly property real side: root.theme.px(PhoneLook.edge) + root.theme.px(2)
        Line { id: name; x: root.theme.px(PhoneLook.inset); y: root.theme.px(6); text: Cal.month(root.month, root.today); size: PhoneLook.text.page; title: true; Accessible.role: Accessible.Heading; Accessible.name: text }
        WeekHeads { id: heads; x: whole.side; y: name.y + name.height + root.theme.px(12); width: parent.width - 2 * x; lit: Cal.weekday(root.today) }
        Pager {
            id: months
            x: whole.side; y: heads.y + heads.height + root.theme.px(3); width: parent.width - 2 * x; height: root.theme.px(6 * 84 + 2)
            spacing: 2 * whole.side
            from: root.m0; to: root.m0 + 240; at: root.month
            onSwiped: at => root.month = at
            delegate: MonthGrid {
                required property int index
                width: months.width; month: root.m0 + index; today: root.today; lit: root.chosen; soft: root.today
                least: root.what === "start" || !root.d ? -1000000 : Cal.first(root.d)
                onChosen: day => root.choose(day)
            }
        }
    }
    bar: Column {
        width: parent.width; spacing: root.theme.px(6)
        WordChoice { visible: root.what !== "until"; x: root.theme.px(10); at: root.what; words: [{ id: "start", label: "First day" }, { id: "end", label: "Last day" }]; onChosen: id => { root.what = id; root.turn() } }
        PillButton { width: parent.width; strong: true; label: "Done"; onTapped: root.back() }
    }
}
