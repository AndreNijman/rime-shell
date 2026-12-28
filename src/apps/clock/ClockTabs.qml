import QtQuick
import "../../"
import "../../mobile"
import "../../services"
import "../kit"

// The app's first page on a phone, and all of it in a narrow window: the alarms, the timers or the stopwatch, with the
// tabs to go between them and what is pressed most along the bottom.
Item {
    id: root
    property var app: null
    property bool shown: true
    signal back()
    readonly property ThemeSet theme: Phone.theme
    readonly property var ids: ["alarms", "timers", "stopwatch"]
    readonly property string page: root.app ? root.app.page : "alarms"
    // How much of a page's foot lies under the tabs and the button over them.
    readonly property real covered: tabs.height + tabs.over + root.theme.px(16)
    Binding { target: root.app; property: "covered"; value: root.covered; when: root.app !== null }

    TabView {
        id: view
        anchors.fill: parent
        current: root.ids.indexOf(root.page)
        component Part: Item {
            id: part
            required property string of
            required property string file
            width: view.width; height: view.height
            Heading { id: title; text: root.app ? root.app.names[part.of] : "" }
            Loader {
                anchors { top: title.bottom; topMargin: root.theme.px(20); bottom: parent.bottom; left: parent.left; right: parent.right }
                // Made when it is first asked for, and then kept as it was left.
                active: root.app !== null && (root.page === part.of || item !== null)
                source: part.file
                onLoaded: item.app = root.app
            }
        }
        Part { of: "alarms"; file: "AlarmsPhone.qml" }
        Part { of: "timers"; file: "TimersPhone.qml" }
        Part { of: "stopwatch"; file: "StopwatchPage.qml" }
    }
    Tabs {
        id: tabs
        over: add.visible ? add.height + root.theme.px(12) : 0
        tabs: [{ id: "alarms", label: "Alarms", glyph: "bell" }, { id: "timers", label: "Timers", glyph: "timer" }, { id: "stopwatch", label: "Stopwatch", glyph: "play" }]
        at: root.page
        onChosen: id => root.app.go(id)
    }
    Press {
        id: add
        readonly property bool alarm: root.page === "alarms"
        visible: alarm || root.page === "timers" && ClockService.timers.length === 0
        anchors { bottom: tabs.top; bottomMargin: root.theme.px(PhoneLook.gap); left: parent.left; right: parent.right; leftMargin: root.theme.px(PhoneLook.edge); rightMargin: root.theme.px(PhoneLook.edge) }
        enabled: ClockService.available
        main: true; glyph: Phone.desk ? "󰐕" : "plus"; label: alarm ? "New alarm" : "New timer"; name: alarm ? "Add an alarm" : "Add a timer"
        onTapped: root.app.add(alarm ? "alarm" : "timer")
    }
}
