import QtQuick
import "../"
import "../../"

// The tests that need the whole window. Touch: every square a finger crosses
// lights up, so a dead patch stays dark. Colour: one flat colour at a time, for
// spotting a dead pixel or a tint. The button that ends either is always there.
Rectangle {
    id: root
    readonly property ThemeSet theme: Phone.theme
    readonly property bool touch: HardwareState.test === "touch"
    readonly property var colours: [[1, 0, 0], [0, 1, 0], [0, 0, 1], [1, 1, 1], [0.5, 0.5, 0.5], [0, 0, 0]].map(c => Qt.rgba(c[0], c[1], c[2], 1))
    property int shown: 0
    color: root.touch ? PhoneLook.page : root.colours[root.shown]

    readonly property int across: 9
    readonly property int down: Math.max(1, Math.round(height / (width / across)))
    property var hit: ({})
    property int count: 0
    function mark(points) {
        for (const p of points) {
            const x = Math.floor(p.x / (width / root.across)), y = Math.floor(p.y / (height / root.down))
            if (x < 0 || y < 0 || x >= root.across || y >= root.down) continue
            const at = y * root.across + x
            if (root.hit[at]) continue
            root.hit[at] = true
            root.count += 1
            const square = squares.itemAt(at)
            if (square) square.on = true
        }
    }
    Grid {
        visible: root.touch
        columns: root.across
        Repeater {
            id: squares
            model: root.touch ? root.across * root.down : 0
            Rectangle {
                property bool on: false
                width: root.width / root.across; height: root.height / root.down
                color: on ? PhoneLook.pageButton : "transparent"; border.width: 1; border.color: PhoneLook.pageDivider
            }
        }
    }
    MultiPointTouchArea {
        anchors.fill: parent
        maximumTouchPoints: 10
        property int most: 0
        id: glass
        onPressed: points => { if (!root.touch) root.shown = (root.shown + 1) % root.colours.length }
        onTouchUpdated: points => { if (root.touch) { most = Math.max(most, points.length); root.mark(points) } }
    }
    Rectangle {
        anchors { bottom: parent.bottom; bottomMargin: root.theme.px(20); horizontalCenter: parent.horizontalCenter }
        width: row.implicitWidth + root.theme.px(28); height: root.theme.px(60); radius: root.theme.px(PhoneLook.corner.bubble); color: PhoneLook.pageRaised
        Row {
            id: row
            anchors.centerIn: parent; spacing: root.theme.px(12)
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.touch ? root.count + " of " + root.across * root.down + ", " + glass.most + (glass.most === 1 ? " finger" : " fingers") : "Tap for the next colour"
                color: PhoneLook.pageInk; font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.small)
            }
            TouchButton { label: "Done"; radius: root.theme.px(PhoneLook.corner.control); fill: PhoneLook.pageButton; ink: PhoneLook.pageButtonInk; onTapped: HardwareState.test = "" }
        }
    }
}
