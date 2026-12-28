import QtQuick
import Quickshell
import Quickshell.Io
import "../../"
import "../../mobile"
import "../../components"
import "clock.js" as Fmt

// The seconds while it runs, and the hundredths once it is stopped: nobody reads those as they fly past, and drawing
// them would keep the machine busy. It goes on with the app closed, because all it keeps is when it started.
Item {
    id: root
    property var app: null
    readonly property ThemeSet theme: Phone.theme
    // From the top: the time, its buttons, the laps.
    readonly property bool wide: root.app !== null && root.app.wide
    property real since: 0              // running since, 0 when stopped
    property real held: 0               // from before that
    property var laps: []               // the whole time at each, the first first
    readonly property bool running: root.since !== 0
    readonly property real shown: root.held + (root.running ? Math.max(0, Time.secondsDate.getTime() - root.since) : 0)
    ServiceRef { service: Time; active: root.app !== null && root.app.inFront && root.visible && root.running }

    function total() { return root.held + (root.running ? Date.now() - root.since : 0) }
    function toggle() {
        if (root.running) { root.held = root.total(); root.since = 0 } else root.since = Date.now()
        root.save()
    }
    function lap() {
        if (root.running) root.laps = root.laps.concat(root.total())
        else { root.held = 0; root.laps = [] }
        root.save()
    }
    function save() { file.setText(JSON.stringify({ since: root.since, held: root.held, laps: root.laps }) + "\n") }
    FileView {
        id: file
        path: Quickshell.env("HOME") + "/.config/rime-shell/src/user_data/stopwatch.json"
        printErrors: false; blockLoading: true
        onLoaded: { try { const s = JSON.parse(text()); root.since = s.since; root.held = s.held; root.laps = s.laps } catch (e) { console.warn("rime-clock: stopwatch.json: " + e) } }
    }

    Row {
        id: face
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.theme.px(root.wide ? 24 : root.laps.length ? 26 : 90)
        Behavior on y { enabled: !Motion.reduced; NumberAnimation { duration: Motion.valueFollow } }
        BigTime { id: big; text: Fmt.count(root.shown, true); size: root.wide ? 70 : text.length > 5 ? 100 : 132 }
        Words { anchors { bottom: big.bottom; bottomMargin: Phone.desk ? big.height * 0.14 : -root.theme.px(4) } visible: !root.running && root.held > 0; text: Fmt.hundredths(root.held); numbers: true; size: root.wide ? 24 : 32; quiet: true }
    }
    // The laps: on the column in a window with room, in a card of their own on a phone.
    Rectangle {
        visible: !root.wide && root.laps.length > 0
        x: root.theme.px(12); width: parent.width - 2 * x
        y: laps.y; height: laps.height
        radius: root.theme.px(30); color: Look.group
    }
    ListView {
        id: laps
        readonly property real side: root.wide ? Phone.edge : root.theme.px(32)
        anchors { left: parent.left; right: parent.right; leftMargin: side; rightMargin: side }
        readonly property real under: foot.y + foot.height + root.theme.px(root.wide ? 16 : 30)
        readonly property real room: parent.height - under - (root.wide ? 0 : root.app ? root.app.covered : 0)
        y: under; height: root.wide ? room : Math.min(room, contentHeight + topMargin + bottomMargin)
        topMargin: root.wide ? 0 : root.theme.px(3); bottomMargin: topMargin
        clip: true; interactive: contentHeight + topMargin + bottomMargin > height; boundsBehavior: Flickable.StopAtBounds
        // The newest on top.
        model: root.laps.map((at, i) => ({ n: i + 1, at: at, took: at - (i ? root.laps[i - 1] : 0) })).reverse()
        delegate: Item {
            id: lapRow
            required property var modelData
            width: ListView.view.width; height: root.theme.px(root.wide ? 44 : 56)
            Words { anchors.verticalCenter: parent.verticalCenter; text: "Lap " + lapRow.modelData.n; quiet: true }
            Words { anchors.centerIn: parent; numbers: true; text: Fmt.count(lapRow.modelData.took, true) + Fmt.hundredths(lapRow.modelData.took) }
            Words { anchors { right: parent.right; verticalCenter: parent.verticalCenter } numbers: true; quiet: true; text: Fmt.count(lapRow.modelData.at, true) + Fmt.hundredths(lapRow.modelData.at) }
        }
    }
    Row {
        id: foot
        y: face.y + face.height + root.theme.px(24)
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.wide ? parent.width - 2 * root.theme.px(12) : root.theme.px(300)
        spacing: root.theme.px(10)
        Press {
            width: (foot.width - foot.spacing) / 2
            enabled: root.running || root.held > 0
            label: root.running ? "Lap" : "Reset"
            onTapped: root.lap()
        }
        Press {
            width: (foot.width - foot.spacing) / 2
            main: true; label: root.running ? "Stop" : "Start"
            onTapped: root.toggle()
        }
    }
}
