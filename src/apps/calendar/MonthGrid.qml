import QtQuick
import "../../"
import "../../mobile"
import "calendar.js" as Cal

// The weeks of a month. `lift` takes the week of `held` to the top; the others go at once, and `others` is how far they
// have come back.
Item {
    id: root
    property int month: 0
    property int today: -1
    property int lit: root.today
    property int soft: -1
    property int least: -1000000
    property var bars: ({})
    property int held: -1
    property real lift: 0
    property real others: 1
    signal chosen(int day)

    readonly property var weeks: Cal.weeks(root.month)
    readonly property int row: root.weeks.indexOf(Cal.monday(root.held))
    implicitHeight: root.weeks.length * Phone.theme.px(84)

    Repeater {
        model: root.weeks
        WeekRow {
            required property int index
            required property int modelData
            readonly property bool kept: index === root.row
            width: root.width
            start: modelData; month: root.month; today: root.today; lit: root.lit; soft: root.soft; least: root.least
            bars: root.bars[modelData] || []
            y: index * height * (kept ? 1 - root.lift : 1) + (kept ? 0 : Math.round((index < root.row ? -1 : 1) * (1 - root.others) * Phone.theme.px(30)))
            opacity: kept ? 1 : root.others
            visible: opacity > 0
            onChosen: day => root.chosen(day)
        }
    }
}
