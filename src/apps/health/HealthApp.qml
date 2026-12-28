import QtQuick
import Quickshell
import Quickshell.Io
import "../../"
import "../../mobile"
import "../clock"
import "../clock/clock.js" as Clock
import "health.js" as Read

// The Health app: one day at a time, and the last thirty along the bottom, each as tall as its steps. It only reads
// (src/scripts/rime-health.py); a watch, or the Android phone a watch is set up with, writes.
FocusScope {
    id: app
    readonly property ThemeSet theme: Phone.theme
    // Whether a person is looking. Nothing is read otherwise.
    property bool inFront: true
    property var days: []
    property string chosen: ""          // "" is today
    readonly property var day: app.days.find(d => d.day === app.chosen) ?? app.days[app.days.length - 1] ?? null
    readonly property var nights: Read.nights(app.day?.sleep)
    readonly property bool nothing: app.days.length > 0 && app.days.every(Read.empty)
    readonly property real most: Math.max(1, ...app.days.map(d => d.steps ?? 0))

    function when(ms) { const d = new Date(ms); return (Clock.time(d.getHours(), d.getMinutes(), Time.use24h) + " " + Clock.meridiem(d.getHours(), Time.use24h)).trim() }
    function date(day) { const [y, m, d] = day.split("-").map(Number); return new Date(y, m - 1, d) }
    function title(day) {
        const back = app.days.length - 1 - app.days.findIndex(d => d.day === day)
        return back === 0 ? "Today" : back === 1 ? "Yesterday" : app.date(day).toLocaleDateString(Qt.locale(), "dddd d MMMM")
    }

    onInFrontChanged: if (inFront) read.running = true
    Component.onCompleted: read.running = true
    Timer { interval: 60000; repeat: true; running: app.inFront; onTriggered: read.running = true }
    Process {
        id: read
        command: ["python3", "-I", Quickshell.shellDir + "/src/scripts/rime-health.py"]
        stdout: StdioCollector {
            // Only a change redraws anything.
            onStreamFinished: { if (text !== "" && text !== app.was) { app.was = text; app.days = JSON.parse(text) } }
        }
        stderr: SplitParser { onRead: line => console.warn(line) }
    }
    property string was: ""

    Shortcut { sequences: ["Alt+Left", "Back"]; context: Qt.ApplicationShortcut; onActivated: app.chosen = "" }
    Rectangle { anchors.fill: parent; color: Theme.background }

    Words {
        id: title
        x: Phone.edge; y: app.theme.px(14); width: parent.width - 2 * x
        text: app.day && !app.nothing ? app.title(app.day.day) : "Health"; size: 28; strong: true
        Accessible.role: Accessible.Heading; Accessible.name: text
    }

    Column {
        anchors { left: parent.left; right: parent.right; margins: Phone.edge; verticalCenter: parent.verticalCenter }
        spacing: app.theme.px(12)
        visible: app.nothing
        Words { width: parent.width; text: "No readings yet"; size: 22; strong: true }
        Words {
            width: parent.width; quiet: true; wrapMode: Text.Wrap; lineHeight: 1.25; elide: Text.ElideNone
            text: "Heart rate, steps and distance come from a watch joined to this phone: open Rime on the watch and turn on Health.\n\n" +
                  "Sleep stages, blood oxygen, exercise and weight come from the Android phone the watch is set up with: in the Rime app there, " +
                  "open Display, then Health on your computer."
        }
    }

    Flickable {
        id: scroll
        anchors { top: title.bottom; topMargin: app.theme.px(12); bottom: caption.top; bottomMargin: app.theme.px(8); left: parent.left; right: parent.right; leftMargin: app.theme.px(12); rightMargin: app.theme.px(12) }
        visible: !app.nothing
        clip: true; boundsBehavior: Flickable.StopAtBounds
        contentHeight: cards.height
        Column {
            id: cards
            width: scroll.width
            spacing: app.theme.px(8)
            Card { visible: Read.empty(app.day); name: "Nothing recorded"; value: "No readings"; more: "Nothing has arrived for this day." }
            Repeater {
                model: app.nights
                Card {
                    id: slept
                    required property var modelData
                    name: modelData.slept < 3 * 3600000 ? "Nap" : "Sleep"
                    value: Read.length(modelData.slept)
                    more: modelData.stages.length ? "" : app.when(modelData.start) + " to " + app.when(modelData.end)
                    Loader {
                        width: parent.width; active: slept.modelData.stages.length > 0
                        sourceComponent: Night { night: slept.modelData; from: app.when(slept.modelData.start); until: app.when(slept.modelData.end) }
                    }
                }
            }
            Card {
                visible: app.day?.steps !== undefined
                name: "Steps"; value: Read.grouped(app.day?.steps ?? 0)
                more: [app.day?.metres ? Read.distance(app.day.metres) : "", app.day?.kcal ? Read.grouped(app.day.kcal) + " kcal" : ""].filter(t => t).join(", ")
            }
            Card {
                visible: app.day?.heart !== undefined
                name: "Heart rate"; value: (app.day?.heart?.[1] ?? 0) + " bpm on average"
                more: "From " + (app.day?.heart?.[0] ?? 0) + " to " + (app.day?.heart?.[2] ?? 0)
            }
            Card {
                readonly property var o: app.day?.oxygen ? Read.oxygen(app.day.oxygen) : null
                visible: o !== null
                name: "Blood oxygen"; value: (o?.mean ?? 0) + "% on average"; more: "Lowest " + (o?.low ?? 0) + "%"
            }
            Repeater {
                model: app.day?.exercise ?? []
                Card {
                    required property var modelData
                    name: "Exercise"; value: Read.kind(modelData.kind); more: Read.length(modelData.end - modelData.start) + " from " + app.when(modelData.start)
                }
            }
            Card {
                visible: app.day?.weight !== undefined
                name: "Weight"; value: app.day?.weight ? Read.last(app.day.weight)[1] + " kg" : ""
                more: app.day?.fat ? Read.last(app.day.fat)[1] + "% body fat" : ""
            }
        }
    }

    Words { id: caption; visible: strip.visible; x: Phone.edge; anchors { bottom: strip.top; bottomMargin: app.theme.px(2) } text: "Steps"; size: 12; quiet: true }
    ListView {
        id: strip
        anchors { bottom: parent.bottom; bottomMargin: app.theme.px(12); left: parent.left; right: parent.right; leftMargin: app.theme.px(12); rightMargin: app.theme.px(12) }
        height: app.theme.px(108)
        visible: !app.nothing
        orientation: ListView.Horizontal; layoutDirection: Qt.RightToLeft
        clip: true; boundsBehavior: Flickable.StopAtBounds
        // By number, so that a new reading changes the bars and does not scroll the strip back.
        model: app.days.length
        delegate: Item {
            id: one
            required property int index
            readonly property var of: app.days[app.days.length - 1 - index]
            readonly property bool on: app.day === of
            width: Math.floor(strip.width / 7); height: strip.height
            Accessible.role: Accessible.Button
            Accessible.name: app.title(of.day) + ", " + (of.steps === undefined ? "no steps" : Read.grouped(of.steps) + " steps")
            Accessible.onPressAction: app.chosen = of.day
            Rectangle { anchors { fill: parent; margins: 1 } radius: app.theme.px(16); color: one.on ? Theme.surfaceSelected : press.pressed ? Theme.surfaceRaised : "transparent" }
            Rectangle {
                anchors { bottom: letter.top; bottomMargin: app.theme.px(6); horizontalCenter: parent.horizontalCenter }
                width: app.theme.px(14); height: one.of.steps ? Math.max(3, app.theme.px(48) * one.of.steps / app.most) : 0
                topLeftRadius: 4; topRightRadius: 4; color: one.on ? Theme.active : Theme.textTertiary
            }
            Words { id: letter; anchors { bottom: number.top; horizontalCenter: parent.horizontalCenter } text: app.date(one.of.day).toLocaleDateString(Qt.locale(), "ddd"); size: 12; quiet: !one.on }
            Words { id: number; anchors { bottom: parent.bottom; bottomMargin: app.theme.px(8); horizontalCenter: parent.horizontalCenter } text: app.date(one.of.day).getDate(); size: 14; strong: one.on; quiet: !one.on }
            MouseArea { id: press; anchors.fill: parent; onClicked: { app.chosen = one.of.day; scroll.contentY = 0 } }
        }
    }
}
