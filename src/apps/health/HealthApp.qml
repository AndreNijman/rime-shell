import QtQuick
import Quickshell
import Quickshell.Io
import "../../"
import "../../mobile"
import "../clock"
import "../kit" as Kit
import "../clock/clock.js" as Clock
import "health.js" as Read

// The Health app: one day at a time, and the last thirty along the bottom, each as tall as its steps. It only reads
// (src/scripts/rime-health.py); a watch, another machine of this person's with a watch, or the Android phone a watch is
// set up with, writes.
FocusScope {
    id: app
    readonly property Item health: app      // where a name of its own is `app` already
    readonly property ThemeSet theme: Phone.theme
    // Whether a person is looking. Nothing is read otherwise.
    property bool inFront: true
    property var days: []
    property var watch: null            // joined to another machine: how it was when that one last said
    property var peers: []
    readonly property bool wide: app.width >= app.theme.px(820)
    readonly property real chart: app.theme.px(app.wide ? 220 : 150)
    property string chosen: ""          // "" is today
    readonly property var day: app.days.find(d => d.day === app.chosen) ?? app.days[app.days.length - 1] ?? null
    readonly property var nights: Read.nights(app.day?.sleep)
    readonly property bool nothing: app.days.length > 0 && app.days.every(Read.empty)
    // How much of the page's foot lies under the tabs.
    readonly property real covered: tabs.visible ? tabs.height + app.theme.px(16) : 0
    readonly property real most: Math.max(1, ...app.days.map(d => d.steps ?? 0))

    function when(ms) { const d = new Date(ms); return (Clock.time(d.getHours(), d.getMinutes(), Time.use24h) + " " + Clock.meridiem(d.getHours(), Time.use24h)).trim() }
    function minute(m) { return app.when(new Date(2000, 0, 1, 0, m).getTime()) }
    function step(by) { const to = app.days[app.days.indexOf(app.day) + by]; if (to) app.pick(to.day) }
    function pick(day) { app.chosen = day; scroll.contentY = 0 }
    function date(day) { const [y, m, d] = day.split("-").map(Number); return new Date(y, m - 1, d) }
    function title(day, brief) {
        const back = app.days.length - 1 - app.days.findIndex(d => d.day === day)
        return back === 0 ? "Today" : back === 1 ? "Yesterday" : app.date(day).toLocaleDateString(Qt.locale(), brief ? "ddd d MMMM" : "dddd d MMMM")
    }

    onInFrontChanged: if (inFront) app.look()
    Component.onCompleted: app.look()
    function look() { read.running = true; app.ask() }
    // A machine with a watch sends what is new when it is asked after, a moment later.
    function ask() {
        if (!Phone.desk || app.peers.length === 0 || Date.now() - app.asked < 30000) return
        app.asked = Date.now()
        for (const id of app.peers) if (/^[A-Za-z0-9_-]{1,64}$/.test(id)) Quickshell.execDetached(["rime", "remote", "computers", "ping", id])
        soon.restart()
    }
    property real asked: 0
    onPeersChanged: app.ask()
    Timer { id: soon; interval: 3000; onTriggered: read.running = true }
    Timer { interval: 60000; repeat: true; running: app.inFront; onTriggered: read.running = true }
    Process {
        id: read
        command: ["python3", "-I", Quickshell.shellDir + "/src/scripts/rime-health.py"]
        stdout: StdioCollector {
            // Only a change redraws anything.
            onStreamFinished: { if (text !== "" && text !== app.was) { app.was = text; const all = JSON.parse(text); app.days = all.days; app.watch = all.watch; if (all.peers.join() !== app.peers.join()) app.peers = all.peers } }
        }
        stderr: SplitParser { onRead: line => console.warn(line) }
    }
    property string was: ""
    property string page: "today"       // or "sharing", on a phone
    readonly property bool sharing: app.page === "sharing" && !Phone.desk && !app.wide
    readonly property var pulse: app.day?.pulse?.[app.day.pulse.length - 1] ?? null
    // The last reading is what the heart does now, for a quarter of an hour.
    readonly property bool lately: app.pulse !== null && app.day === app.days[app.days.length - 1] && (n => n >= 0 && n <= 15)(Time.date.getHours() * 60 + Time.date.getMinutes() - app.pulse[0])

    Shortcut { sequences: ["Alt+Left", "Back"]; context: Qt.ApplicationShortcut; onActivated: { app.page = "today"; app.chosen = "" } }
    Keys.enabled: Phone.desk
    Keys.onLeftPressed: app.step(-1)
    Keys.onRightPressed: app.step(1)
    Rectangle { anchors.fill: parent; color: Look.page }

    Kit.TabView {
        id: view
        anchors.fill: parent
        current: app.sharing ? 1 : 0
        Item {
            width: view.width; height: view.height
            Row {
                id: turn
                visible: app.wide
                anchors { right: parent.right; rightMargin: app.theme.px(24); verticalCenter: title.verticalCenter }
                spacing: app.theme.px(8)
                Words {
                    anchors.verticalCenter: parent.verticalCenter; rightPadding: app.theme.px(12); quiet: true
                    visible: app.watch !== null
                    text: !app.watch ? "" : app.watch.name + (typeof app.watch.battery === "number" ? ", " + app.watch.battery + "%" : "") + (app.watch.charging ? ", charging" : "") +
                          ". Heard from " + Read.ago((Time.date, Date.now()) - app.watch.at)       // Time.date: again every minute
                    Accessible.role: Accessible.StaticText; Accessible.name: text
                }
                TouchButton { visible: !app.nothing; enabled: app.days.indexOf(app.day) > 0; glyph: "󰅁"; name: "The day before"; fill: Look.group; onTapped: app.step(-1) }
                TouchButton { visible: !app.nothing; enabled: app.days.indexOf(app.day) < app.days.length - 1; glyph: "󰅂"; name: "The day after"; fill: Look.group; onTapped: app.step(1) }
            }

            Column {
                width: Math.min(parent.width - 2 * Phone.edge, app.theme.px(560))
                anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter }
                spacing: app.theme.px(12)
                visible: app.nothing
                Words { width: parent.width; text: "No readings yet"; size: 22; strong: true }
                Words {
                    width: parent.width; quiet: true; wrapMode: Text.Wrap; lineHeight: 1.25; elide: Text.ElideNone
                    text: (Phone.desk ? "Heart rate, steps and sleep come from a watch joined to your Rime phone: pair this computer with the phone, then there open Settings, " +
                                        "Devices, and share the watch's readings with it.\n\n"
                                      : "Heart rate, steps and distance come from a watch joined to this phone: open Rime on the watch and turn on Health.\n\n") +
                          "Sleep stages, blood oxygen, exercise and weight come from the Android phone the watch is set up with: in the Rime app there, " +
                          "open Display, then Health on your computer."
                }
            }

            Flickable {
                id: scroll
                anchors { top: app.wide ? title.bottom : parent.top; topMargin: app.wide ? app.theme.px(24) : 0; bottom: app.wide ? caption.top : parent.bottom; bottomMargin: app.wide ? app.theme.px(8) : 0; left: parent.left; right: parent.right; leftMargin: app.theme.px(app.wide ? 24 : 12); rightMargin: app.theme.px(app.wide ? 24 : 12) }
                visible: !app.nothing
                clip: true; boundsBehavior: Flickable.StopAtBounds
                contentHeight: cards.y + cards.height + app.covered
                Cards {
                    id: cards
                    y: app.wide ? 0 : app.theme.px(44 + 20) + title.height
                    width: scroll.width
                    flat: !app.wide; gap: app.theme.px(app.wide ? 16 : 10)
                    columns: Math.max(1, Math.min(3, Math.floor(width / app.theme.px(400))))
                    Card {
                        visible: app.day?.steps !== undefined || !app.wide
                        main: true; glyph: "󰄨"; name: "Steps"; none: app.day?.steps === undefined; value: none ? "" : Read.grouped(app.day.steps); unit: flat ? "steps" : ""
                        more: [app.day?.metres ? Read.distance(app.day.metres) : "", app.day?.kcal ? Read.grouped(app.day.kcal) + " kcal" : "",
                               flat && Read.block(app.most) !== 2000 ? "a block is " + Read.grouped(Read.block(app.most)) + " steps" : ""].filter(t => t).join(", ")
                        Loader {
                            width: parent.width; height: active ? app.chart : 0; active: app.wide && app.day?.hours !== undefined
                            sourceComponent: DayChart { columns: true; points: Read.hours(app.day?.hours ?? []); unit: "steps"; clock: app.minute }
                        }
                        Loader { width: parent.width; active: !app.wide; visible: active; sourceComponent: WeekChart { app: health } }
                    }
                    Card { visible: app.wide && Read.empty(app.day); name: "Nothing recorded"; value: "No readings"; more: "Nothing has arrived for this day." }
                    Card { visible: !app.wide && app.nights.length === 0; name: "Sleep"; none: true }
                    Repeater {
                        model: app.nights
                        Card {
                            id: slept
                            required property var modelData
                            glyph: "󰋣"; name: modelData.slept < 3 * 3600000 ? "Nap" : "Sleep"
                            value: Read.length(modelData.slept)
                            more: modelData.stages.length && !flat ? "" : app.when(modelData.start) + " to " + app.when(modelData.end)
                            Loader {
                                width: parent.width; active: slept.modelData.stages.length > 0
                                sourceComponent: Night { flat: slept.flat; night: slept.modelData; from: app.when(slept.modelData.start); until: app.when(slept.modelData.end) }
                            }
                        }
                    }
                    Card {
                        readonly property var h: app.day?.heart ?? null
                        visible: h !== null || !app.wide
                        none: h === null
                        glyph: "󰋕"; name: "Heart rate"; value: none ? "" : (app.lately ? app.pulse : h)[1]; unit: !flat ? "" : app.lately ? "now" : "bpm"
                        more: none ? "" : !flat ? "From " + h[0] + " to " + h[2] : app.lately ? h[0] + " to " + h[2] + " today" : "Average, from " + h[0] + " to " + h[2]
                        Loader {
                            width: parent.width; height: active ? app.chart : 0; active: (app.day?.pulse ?? []).length > 1
                            sourceComponent: DayChart { points: app.day?.pulse ?? []; unit: "bpm"; clock: app.minute }
                        }
                    }
                    Card {
                        readonly property var o: app.day?.oxygen ? Read.oxygen(app.day.oxygen) : null
                        visible: o !== null
                        name: "Blood oxygen"; value: (o?.mean ?? 0) + (flat ? "%" : "% on average"); more: (flat ? "Average, lowest " : "Lowest ") + (o?.low ?? 0) + "%"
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
                        name: "Weight"; value: app.day?.weight ? Read.last(app.day.weight)[1] + (flat ? "" : " kg") : ""; unit: flat ? "kg" : ""
                        more: app.day?.fat ? Read.last(app.day.fat)[1] + "% body fat" : ""
                    }
                }
            }

            Words {
                id: title
                readonly property string full: app.day && !app.nothing ? app.title(app.day.day) : "Health"
                x: app.theme.px(app.wide ? 24 : 22); width: parent.width - 2 * x - (app.wide ? turn.width : 0)
                // On a phone it goes with the page, and a small one stays.
                y: app.wide ? app.theme.px(20) : app.theme.px(44) - (scroll.visible ? scroll.contentY : 0)
                // "Wednesday 30 September" has no room there.
                text: app.wide || letters.advanceWidth(full) <= width || !app.day ? full : app.title(app.day.day, true)
                size: app.wide ? 28 : 32; strong: true; font.letterSpacing: Phone.desk ? 0 : -0.02 * Phone.theme.fs(size)
                Accessible.role: Accessible.Heading; Accessible.name: text
                FontMetrics { id: letters; font: title.font }
            }
            Rectangle {
                width: parent.width; height: app.theme.px(48); color: Look.page
                visible: !app.wide && scroll.visible && scroll.contentY > app.theme.px(44)
                Words { anchors.centerIn: parent; text: title.text; size: 17; strong: true; Accessible.ignored: true }
            }

            Words { id: caption; visible: strip.visible; x: title.x; anchors { bottom: strip.top; bottomMargin: app.theme.px(2) } text: "Steps"; size: 12; quiet: true }
            ListView {
                id: strip
                anchors { bottom: parent.bottom; bottomMargin: app.theme.px(12); left: parent.left; right: parent.right; leftMargin: app.theme.px(24); rightMargin: app.theme.px(24) }
                height: app.theme.px(108)
                visible: !app.nothing && app.wide
                orientation: ListView.Horizontal; layoutDirection: Qt.RightToLeft
                clip: true; boundsBehavior: Flickable.StopAtBounds
                // By number, so that a new reading changes the bars and does not scroll the strip back.
                model: app.days.length
                delegate: Item {
                    id: one
                    required property int index
                    readonly property var of: app.days[app.days.length - 1 - index]
                    readonly property bool on: app.day === of
                    width: strip.width / Math.min(30, Math.max(7, Math.floor(strip.width / app.theme.px(36)))); height: strip.height
                    Accessible.role: Accessible.Button
                    Accessible.name: app.title(of.day) + ", " + (of.steps === undefined ? "no steps" : Read.grouped(of.steps) + " steps")
                    Accessible.onPressAction: app.pick(of.day)
                    Rectangle { anchors { fill: parent; margins: 1 } radius: app.theme.px(16); color: one.on ? Look.chosen : press.pressed || press.containsMouse ? Look.group : "transparent" }
                    Rectangle {
                        anchors { bottom: letter.top; bottomMargin: app.theme.px(6); horizontalCenter: parent.horizontalCenter }
                        width: app.theme.px(14); height: one.of.steps ? Math.max(3, app.theme.px(48) * one.of.steps / app.most) : 0
                        topLeftRadius: 4; topRightRadius: 4; color: one.on ? Look.accent : Look.faint
                    }
                    Words { id: letter; anchors { bottom: number.top; horizontalCenter: parent.horizontalCenter } text: app.date(one.of.day).toLocaleDateString(Qt.locale(), "ddd"); size: 12; quiet: !one.on }
                    Words { id: number; anchors { bottom: parent.bottom; bottomMargin: app.theme.px(8); horizontalCenter: parent.horizontalCenter } text: app.date(one.of.day).getDate(); size: 14; strong: one.on; quiet: !one.on }
                    MouseArea { id: press; anchors.fill: parent; hoverEnabled: Phone.desk; onClicked: app.pick(one.of.day) }
                }
            }
        }
        Loader {
            width: view.width; height: view.height
            active: app.sharing || item !== null
            source: "SharingPage.qml"; onLoaded: item.app = app
        }
    }
    Tabs {
        id: tabs
        visible: !app.wide && !Phone.desk
        tabs: [{ id: "today", label: "Today", glyph: "heart" }, { id: "sharing", label: "Sharing", glyph: "laptop" }]
        at: app.page
        onChosen: id => { if (id === "today" && app.page === "today") app.pick(""); app.page = id }
    }
}
