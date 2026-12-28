import QtQuick
import QtQuick.Shapes
import "../../"
import "../../mobile"
import "../clock"
import "health.js" as Read

// One reading across a day, midnight to midnight: a line, or a column for every hour. Pointing at it, a finger on it or
// the arrow keys say what it was then.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property var points: []             // [minute of the day, value]
    property bool columns: false
    property string unit
    property var clock: minute => ""    // how a time of day is written
    readonly property var scale: Read.scale(root.points.map(p => p[1]), root.columns)
    readonly property real side: root.theme.px(44)
    readonly property real room: width - side
    readonly property real floor: height - root.theme.px(22)
    property int at: -1
    onPointsChanged: root.at = -1

    function across(minute) { return root.side + minute / 1440 * root.room }
    function up(value) { return root.floor - (value - root.scale.from) / (root.scale.to - root.scale.from) * (root.floor - root.theme.px(8)) }
    function near(x) {
        const minute = (x - root.side) / root.room * 1440 - (root.columns ? 30 : 0)
        let best = -1
        root.points.forEach((p, i) => { if (best < 0 || Math.abs(p[0] - minute) < Math.abs(root.points[best][0] - minute)) best = i })
        root.at = best
    }

    activeFocusOnTab: Phone.desk
    onActiveFocusChanged: root.at = activeFocus ? root.points.length - 1 : -1
    Keys.onLeftPressed: e => { if (root.at > 0) root.at--; else e.accepted = false }
    Keys.onRightPressed: e => { if (root.at >= 0 && root.at < root.points.length - 1) root.at++; else e.accepted = false }
    Accessible.role: Accessible.Chart
    Accessible.name: tip.visible ? tip.words : "Across the day"
    Accessible.focusable: true

    Repeater {
        model: root.scale.ticks
        Item {
            required property real modelData
            y: root.up(modelData); width: root.width
            Rectangle { x: root.side; width: root.room; height: 1; color: Look.divider }
            Words { anchors { right: parent.left; rightMargin: -root.side + root.theme.px(8); verticalCenter: parent.top } text: Read.grouped(modelData); size: PhoneLook.text.tag; quiet: true }
        }
    }
    Repeater {
        model: [0, 6, 12, 18, 24]
        Words {
            required property int modelData
            x: Math.min(root.width - width, Math.max(root.side, root.across(modelData * 60) - width / 2)); anchors.bottom: parent.bottom
            text: root.clock(modelData % 24 * 60); size: 12; quiet: true
        }
    }
    Repeater {
        model: root.columns ? root.points : []
        Rectangle {
            required property var modelData
            required property int index
            readonly property real slot: root.room / 24
            width: Math.min(root.theme.px(24), slot - 2); x: root.across(modelData[0]) + (slot - width) / 2
            y: root.up(modelData[1]); height: root.floor - y
            topLeftRadius: Math.min(4, height); topRightRadius: topLeftRadius
            color: root.at === index ? Look.accentText : Look.accent
        }
    }
    Repeater {
        model: root.columns ? [] : Read.runs(root.points)
        Shape {
            id: run
            required property var modelData
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: Look.accent; strokeWidth: 2; fillColor: "transparent"
                capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                // One reading alone is a dot.
                PathPolyline { path: (run.modelData.length > 1 ? run.modelData : [run.modelData[0], run.modelData[0]]).map((p, i) => Qt.point(root.across(p[0]) + (run.modelData.length > 1 ? 0 : i * 0.1), root.up(p[1]))) }
            }
        }
    }

    readonly property var here: root.points[root.at] ?? null
    Rectangle { visible: root.here !== null && !root.columns; x: root.here ? root.across(root.here[0]) : 0; width: 1; height: root.floor; color: Look.second }
    Rectangle {
        visible: root.here !== null && !root.columns
        width: root.theme.px(12); height: width; radius: width / 2
        x: root.here ? root.across(root.here[0]) - width / 2 : 0; y: root.here ? root.up(root.here[1]) - height / 2 : 0
        color: Look.accent; border.width: 2; border.color: Look.group
    }
    Rectangle {
        id: tip
        visible: root.here !== null
        readonly property string words: number.text + " " + time.text
        width: said.width + root.theme.px(20); height: said.height + root.theme.px(10); radius: root.theme.px(PhoneLook.corner.inner)
        color: Look.chosen
        x: {
            const point = root.here ? root.across(root.here[0]) + (root.columns ? root.room / 48 : 0) : 0
            const right = point + root.theme.px(12)
            return right + width <= root.width ? right : point - width - root.theme.px(12)
        }
        Row {
            id: said
            anchors.centerIn: parent; spacing: root.theme.px(8)
            Words { id: number; text: root.here ? Read.grouped(root.here[1]) + " " + root.unit : ""; strong: true; size: PhoneLook.text.small }
            Words { id: time; anchors.verticalCenter: parent.verticalCenter; size: PhoneLook.text.label; quiet: true
                text: !root.here ? "" : root.columns ? root.clock(root.here[0]) + " to " + root.clock((root.here[0] + 60) % 1440) : root.clock(root.here[0]) }
        }
    }
    MouseArea {
        anchors.fill: parent
        hoverEnabled: Phone.desk
        onPressed: e => root.near(e.x)
        onPositionChanged: e => root.near(e.x)
        onExited: if (!root.activeFocus) root.at = -1
    }
}
