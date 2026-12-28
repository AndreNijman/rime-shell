import QtQuick
import "../../"
import "../../mobile"
import "../../services"

// The Clock app: alarms, timers and a stopwatch. What is pressed often is along the bottom, where a thumb is. The
// alarms are rime-clock's (ClockService): they ring with this closed.
FocusScope {
    id: app
    readonly property ThemeSet theme: Phone.theme
    // Whether a person is looking at the app. Nothing counts on the screen otherwise.
    property bool inFront: true
    property string page: "alarms"
    property string editing: ""         // "", "alarm" or "timer"
    property var alarm: null            // the one being changed; null is a new one

    readonly property var names: ({ alarms: "Alarms", timers: "Timers", stopwatch: "Stopwatch" })
    readonly property Item editor: edit.item

    function go(page) { app.back(); app.page = page }
    function change(alarm) { app.alarm = alarm; app.editing = "alarm" }
    function add() { app.alarm = null; app.editing = app.page === "timers" ? "timer" : "alarm" }
    function back() { if (app.editing === "") return false; app.editing = ""; nowhere.forceActiveFocus(); return true }
    function say(text) { words.text = text; notice.opacity = 1; hide.restart() }

    Connections { target: ClockService; function onRefused(why) { app.say(why) } }
    Shortcut { sequences: ["Alt+Left", "Back"]; context: Qt.ApplicationShortcut; onActivated: app.back() }
    Item { id: nowhere; focus: true }
    Rectangle { anchors.fill: parent; color: Theme.background }

    Item {
        anchors.fill: parent
        visible: app.editing === ""
        Words {
            id: title
            x: Phone.edge; y: app.theme.px(14); width: parent.width - 2 * x
            text: app.names[app.page]; size: 28; strong: true
            Accessible.role: Accessible.Heading; Accessible.name: text
        }
        Loader {
            id: pageHolder
            anchors { top: title.bottom; topMargin: app.theme.px(10); bottom: tabs.top; left: parent.left; right: parent.right }
            source: ({ alarms: "AlarmsPage.qml", timers: "TimersPage.qml", stopwatch: "StopwatchPage.qml" })[app.page]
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
    Loader {
        id: edit
        anchors.fill: parent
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
