import QtQuick
import "../../"
import "../../mobile"
import "../../services"
import "clock.js" as Clock

// The Clock app: alarms, timers and a stopwatch. What is pressed often is along the bottom, where a thumb is; a window
// with the room for it shows all three side by side. The alarms are rime-clock's (ClockService): they ring with this closed.
FocusScope {
    id: app
    readonly property ThemeSet theme: Phone.theme
    // Whether a person is looking at the app. Nothing counts on the screen otherwise.
    property bool inFront: true
    readonly property bool wide: app.width >= app.theme.px(820)
    property string page: "alarms"
    property string editing: ""         // "", "alarm" or "timer"
    property var alarm: null            // the one being changed; null is a new one

    readonly property var names: ({ alarms: "Alarms", timers: "Timers", stopwatch: "Stopwatch" })
    readonly property var pages: ({ alarms: "AlarmsPage.qml", timers: "TimersPage.qml", stopwatch: "StopwatchPage.qml" })
    readonly property Item editor: edit.item

    function go(page) { app.back(); app.page = page }
    function change(alarm) { app.alarm = alarm; app.editing = "alarm" }
    function add(what) { app.alarm = null; app.editing = what }
    function back() { if (app.editing === "") return false; app.editing = ""; nowhere.forceActiveFocus(); return true }
    function say(text) { words.text = text; notice.opacity = 1; hide.restart() }

    Connections { target: ClockService; function onRefused(why) { app.say(why) } }
    Shortcut { sequences: ["Alt+Left", "Back"]; context: Qt.ApplicationShortcut; onActivated: app.back() }
    Shortcut { sequences: ["Escape"]; enabled: app.editing !== ""; onActivated: app.back() }
    Shortcut { sequences: [StandardKey.New]; enabled: ClockService.available && app.editing === ""; onActivated: app.add("alarm") }
    Item { id: nowhere; focus: true }
    Rectangle { anchors.fill: parent; color: Theme.background }

    // ── With room ───────────────────────────────────────────────────────────
    Loader {
        anchors { fill: parent; margins: app.theme.px(24) }
        active: app.wide
        sourceComponent: Item {
            enabled: app.editing === ""
            Words {
                id: now
                text: Clock.time(Time.date.getHours(), Time.date.getMinutes(), Time.use24h) + (Time.use24h ? "" : " " + Clock.meridiem(Time.date.getHours(), false))
                numbers: true; size: 40
            }
            Words { anchors { left: now.right; leftMargin: app.theme.px(16); baseline: now.baseline } text: Time.date.toLocaleDateString(Qt.locale(), "dddd d MMMM"); quiet: true; size: 16 }
            Words {
                readonly property real next: Math.min(...ClockService.alarms.filter(a => a.next > 0).map(a => a.next))
                visible: isFinite(next)
                anchors { right: parent.right; baseline: now.baseline }
                text: "Next alarm " + (isFinite(next) ? Clock.until(next - Time.date.getTime()) : ""); quiet: true; size: 16
            }
            Row {
                id: columns
                anchors { top: now.bottom; topMargin: app.theme.px(20); bottom: parent.bottom; left: parent.left; right: parent.right }
                spacing: app.theme.px(16)
                component Column3: Rectangle {
                    id: column
                    required property string of
                    property string adds: ""
                    width: (columns.width - 2 * columns.spacing) / 3; height: columns.height
                    radius: app.theme.px(28); color: Theme.surfaceBase; border.width: 1; border.color: Theme.hairline
                    Words {
                        id: heading
                        x: app.theme.px(20); y: app.theme.px(18); text: app.names[column.of]; size: 20; strong: true
                        Accessible.role: Accessible.Heading; Accessible.name: text
                    }
                    TouchButton {
                        visible: column.adds !== ""
                        anchors { right: parent.right; rightMargin: app.theme.px(12); verticalCenter: heading.verticalCenter }
                        width: app.theme.px(44); height: width
                        enabled: ClockService.available
                        glyph: "󰐕"; name: "Add " + (column.adds === "alarm" ? "an alarm" : "a timer"); fill: Theme.active; ink: Theme.onAccent
                        onTapped: app.add(column.adds)
                    }
                    Loader {
                        anchors { top: heading.bottom; topMargin: app.theme.px(18); bottom: parent.bottom; bottomMargin: app.theme.px(12); left: parent.left; right: parent.right }
                        source: app.pages[column.of]
                        onLoaded: item.app = app
                    }
                }
                Column3 { of: "alarms"; adds: "alarm" }
                Column3 { of: "timers"; adds: "timer" }
                Column3 { of: "stopwatch" }
            }
        }
    }

    // ── A phone, or a narrow window ─────────────────────────────────────────
    Item {
        anchors.fill: parent
        visible: !app.wide && app.editing === ""
        Words {
            id: title
            x: Phone.edge; y: app.theme.px(14); width: parent.width - 2 * x
            text: app.names[app.page]; size: 28; strong: true
            Accessible.role: Accessible.Heading; Accessible.name: text
        }
        Loader {
            id: pageHolder
            anchors { top: title.bottom; topMargin: app.theme.px(10); bottom: tabs.top; left: parent.left; right: parent.right }
            source: app.wide ? "" : app.pages[app.page]
            onLoaded: item.app = app
        }
        Row {
            id: tabs
            anchors { bottom: parent.bottom; bottomMargin: app.theme.px(12); horizontalCenter: parent.horizontalCenter }
            width: parent.width - 2 * app.theme.px(12)
            spacing: app.theme.px(8)
            Repeater {
                model: ["alarms", "timers", "stopwatch"]
                TouchButton {
                    required property string modelData
                    width: (tabs.width - 2 * tabs.spacing) / 3; height: app.theme.px(56)
                    label: app.names[modelData]
                    fill: app.page === modelData ? Theme.surfaceSelected : "transparent"
                    ink: app.page === modelData ? Theme.accentText : Theme.textSecondary
                    onTapped: app.go(modelData)
                }
            }
        }
    }
    Rectangle {
        anchors.fill: parent
        visible: app.wide && app.editing !== ""
        color: Qt.alpha(Theme.fixedDark, 0.5)
        MouseArea { anchors.fill: parent; onClicked: app.back() }
    }
    Rectangle {
        anchors { fill: edit; margins: -app.theme.px(12) }
        visible: app.wide && app.editing !== ""
        radius: app.theme.px(32); color: Theme.surfaceOverlay
        MouseArea { anchors.fill: parent }
    }
    Loader {
        id: edit
        anchors.centerIn: parent
        width: app.wide ? app.theme.px(420) : parent.width
        height: app.wide ? Math.min(parent.height - app.theme.px(24), app.theme.px(app.editing === "timer" ? 590 : 540)) : parent.height
        source: app.editing === "alarm" ? "AlarmEditor.qml" : app.editing === "timer" ? "TimerEditor.qml" : ""
        onLoaded: item.app = app
    }

    // How the last thing pressed went, when it needs saying.
    Rectangle {
        id: notice
        anchors { top: parent.top; topMargin: app.theme.px(70); horizontalCenter: parent.horizontalCenter }
        width: Math.min(app.width - 2 * Phone.edge, words.implicitWidth + app.theme.px(40)); height: app.theme.px(48)
        radius: height / 2; color: Theme.surfaceSelected
        visible: opacity > 0; opacity: 0
        Behavior on opacity { NumberAnimation { duration: Motion.fadeIn } }
        Words { id: words; anchors.centerIn: parent; width: Math.min(implicitWidth, parent.width - app.theme.px(40)) }
        Timer { id: hide; interval: 3500; onTriggered: notice.opacity = 0 }
        MouseArea { anchors.fill: parent; onClicked: notice.opacity = 0 }
        Accessible.role: Accessible.AlertMessage; Accessible.name: words.text
    }
}
