import QtQuick
import "../../"
import "../../mobile"
import "../clock"
import "health.js" as Read

// How a night went, stage by stage: a lane each, named with its total, so the place says the stage and the colour does
// not have to.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property var night
    property string from
    property string until
    property bool flat: false           // the hours are said above it
    readonly property real lane: root.theme.px(root.flat ? 28 : 34)
    readonly property real side: root.theme.px(root.flat ? 108 : 124)
    height: Read.LANES.length * lane + (root.flat ? 0 : root.theme.px(26))

    Repeater {
        model: Read.LANES
        Item {
            id: row
            required property string modelData
            required property int index
            y: index * root.lane; width: root.width; height: root.lane
            Words { anchors.verticalCenter: parent.verticalCenter; text: Read.NAMES[row.modelData]; size: 13; font.weight: root.flat ? Font.Medium : Font.Normal }
            Words {
                readonly property string all: Read.length(root.night.time[row.modelData] || 0)
                x: root.flat ? root.theme.px(52) : root.side - root.theme.px(12) - width; anchors.verticalCenter: parent.verticalCenter
                text: !root.flat ? all.replace(" min", " m") : all.includes(" h ") ? all.replace(" min", "") : all; size: 13; quiet: true
            }
            Rectangle { visible: !root.flat; x: root.side; anchors.verticalCenter: parent.verticalCenter; width: parent.width - x; height: 1; color: Look.divider }
        }
    }
    Repeater {
        model: Read.bars(root.night)
        Rectangle {
            required property var modelData
            readonly property real room: root.width - root.side
            x: root.side + modelData.from * room
            y: modelData.lane * root.lane + (root.lane - height) / 2
            width: Math.max(2, (modelData.to - modelData.from) * room); height: root.theme.px(root.flat ? 18 : 16)
            radius: Math.min(root.flat ? height / 2 : 4, width / 2); color: Look.accent
        }
    }
    Words { visible: !root.flat; x: root.side; anchors.bottom: parent.bottom; text: root.from; size: 12; quiet: true }
    Words { visible: !root.flat; anchors { right: parent.right; bottom: parent.bottom } text: root.until; size: 12; quiet: true }
}
