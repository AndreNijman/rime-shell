import QtQuick
import "../"
import "../../"
import "../../services"
import "../../apps/calendar/calendar.js" as Cal
import "../../services/home/month.js" as Month

// The days round today and what is coming up; the month's name opens the whole
// month, to look forward and back in.
BarCard {
    id: root
    property bool live: false
    property bool whole: false
    onLiveChanged: if (root.live) root.whole = false
    onWholeChanged: root._month = Time.date.getMonth() + 12 * Time.date.getFullYear()
    gap: root.theme.px(12)

    readonly property var    now: Time.date
    readonly property string today: Qt.formatDate(root.now, "yyyy-MM-dd")
    property int _month: 0               // months since year 0
    readonly property var names: ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    readonly property var events: CalendarService.available
        ? CalendarService.soon.filter(e => !e.cancelled && e.end > root.now.getTime()).slice(0, 3) : []

    Item {
        width: parent.width; height: root.theme.px(24)
        BarText {
            height: parent.height; k: root.k
            text: root.whole ? root.names[root._month % 12] + " " + Math.floor(root._month / 12) : root.names[root.now.getMonth()]
            font.pixelSize: root.theme.fs(15); font.weight: Font.DemiBold; color: Theme.textPrimary
        }
        Row {
            anchors { right: parent.right; rightMargin: -root.theme.px(6); verticalCenter: parent.verticalCenter }
            BarGlyphButton { visible: root.whole; icon: "back"; label: "Previous month"; iconSize: root.theme.px(15); onActivated: root._month-- }
            BarGlyphButton { visible: root.whole; icon: "forward"; label: "Next month"; iconSize: root.theme.px(15); onActivated: root._month++ }
            BarGlyphButton {
                objectName: "wholeMonth"
                icon: root.whole ? "close" : "chevron"; iconSize: root.theme.px(15)
                label: root.whole ? "Close the month" : "Show the whole month"
                onActivated: root.whole = !root.whole
            }
        }
    }

    component Day: Item {
        property string name: ""
        property int    number: 0
        property bool   on: false
        property bool   faint: false
        height: (name !== "" ? root.theme.px(20) : 0) + box.height
        BarText { visible: parent.name !== ""; anchors.horizontalCenter: parent.horizontalCenter; k: root.k; text: parent.name; font.pixelSize: root.theme.fs(11); font.weight: Font.Normal; color: Theme.textSecondary }
        Rectangle {
            id: box
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
            width: Math.min(parent.width, root.theme.px(28)); height: root.theme.px(parent.name !== "" ? 28 : 22)
            radius: root.theme.px(parent.name !== "" ? 9 : 7)
            color: parent.on ? Theme.active : "transparent"
            BarText { anchors.centerIn: parent; k: root.k; text: parent.parent.number; font.weight: Font.DemiBold; color: parent.parent.on ? Theme.onAccent : parent.parent.faint ? Theme.textTertiary : Theme.textPrimary }
        }
    }

    Row {
        visible: !root.whole
        width: parent.width
        Repeater {
            model: 6
            Day {
                required property int index
                readonly property date at: { root.today; const d = new Date(root.now); d.setHours(12, 0, 0, 0); d.setDate(d.getDate() + index - 3); return d }
                width: parent.width / 6
                name: ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][at.getDay()]
                number: at.getDate(); on: index === 3
                faint: at.getMonth() !== root.now.getMonth()
            }
        }
    }
    Column {
        visible: !root.whole
        width: parent.width
        spacing: root.theme.px(8)
        Repeater {
            model: root.events
            Row {
                id: event
                required property var modelData
                readonly property var cal: CalendarService.calendar(modelData.calendar)
                readonly property int day: Math.max(Cal.first(modelData), Cal.dayOf(root.now.getTime()))
                spacing: root.theme.px(10)
                width: parent.width
                Rectangle { width: root.theme.px(3); height: root.theme.px(30); radius: width / 2; color: event.day === Cal.dayOf(root.now.getTime()) ? Theme.active : Theme.outlineStrong; anchors.verticalCenter: parent.verticalCenter }
                Column {
                    width: parent.width - root.theme.px(13)
                    BarText { width: parent.width; k: root.k; text: event.modelData.title || "Untitled"; textFormat: Text.PlainText; font.weight: Font.DemiBold; color: Theme.textPrimary; elide: Text.ElideRight }
                    BarText {
                        width: parent.width; k: root.k; textFormat: Text.PlainText
                        text: [event.day === Cal.dayOf(root.now.getTime()) ? "" : Cal.near(event.day, Cal.dayOf(root.now.getTime())),
                               Cal.when(event.modelData, event.day, Time.use24h), event.modelData.place || ""].filter(t => t !== "").join(", ")
                        font.pixelSize: root.theme.fs(12); font.weight: Font.Normal; color: Theme.textSecondary; elide: Text.ElideRight
                    }
                }
            }
        }
        BarText {
            visible: CalendarService.available && root.events.length === 0
            k: root.k; text: "Nothing planned this week"; font.weight: Font.Normal; color: Theme.textSecondary
        }
    }
    Grid {
        id: grid
        visible: root.whole
        columns: 7
        width: parent.width
        readonly property int hereMonth: root.now.getMonth() + 12 * root.now.getFullYear()
        Repeater {
            model: ["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"]
            BarText { required property string modelData; width: grid.width / 7; height: root.theme.px(18); horizontalAlignment: Text.AlignHCenter; k: root.k; text: modelData; font.pixelSize: root.theme.fs(11); font.weight: Font.Normal; color: Theme.textSecondary }
        }
        Repeater {
            model: root.whole ? Month.days(Math.floor(root._month / 12), root._month % 12) : []
            Day {
                required property var modelData
                width: grid.width / 7
                number: modelData.n; faint: !modelData.cur
                on: modelData.cur && grid.hereMonth === root._month && modelData.n === root.now.getDate()
            }
        }
    }
}
