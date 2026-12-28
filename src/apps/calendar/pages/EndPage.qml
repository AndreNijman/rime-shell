import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../../../services"
import "../calendar.js" as Cal

// When it ends, where that isn't one of the usual lengths.
AppPage {
    id: root
    property var app: null
    readonly property var d: root.app ? root.app.draft : null
    title: "Ends"
    subtitle: !root.d ? "" : (Cal.last(root.d) > Cal.first(root.d) ? Cal.date(Cal.last(root.d), root.app.today) + ", " : "") + Cal.length(root.d.end - root.d.start) + " after " + Cal.clock(root.d.start, Time.use24h)
    Item { width: 1; height: root.theme.px(26) }
    SetTime {
        tall: root.theme.px(160); minutes: root.d ? Cal.minutes(root.d.end) : 0
        onTurned: m => root.app.set(Cal.ends(root.d, m))
    }
    bar: PillButton { width: parent.width; strong: true; label: "Done"; onTapped: root.back() }
}
