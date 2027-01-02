import QtQuick
import Quickshell
import "../"
import "../state"
import "../../"
import "../../components"
import "../../services"

// The timer, the alarms and the stopwatch, each a line; the timer and the
// alarms open in the card itself. Under them, what is under way.
BarCard {
    id: root
    property bool live: false
    property string view: ""             // "", timer, alarms
    property bool adding: false
    onLiveChanged: if (root.live) { root.view = ""; root.adding = false }
    onViewChanged: root.adding = root.view === "alarms" && ClockTimers._alarms.length === 0
    onAddingChanged: if (root.adding) { const at = ClockTimers.nextFive(); newAlarm.initialize(at[0], at[1]) }
    gap: root.theme.px(6)
    ServiceRef { service: ClockTimers; active: root.live }

    readonly property var next: ClockState.nextAlarm
    function hour(h, m) { return Time.use24h ? h + ":" + ClockTimers._zp(m) : (h % 12 || 12) + ":" + ClockTimers._zp(m) + (h < 12 ? " AM" : " PM") }
    function start(minutes) { ClockTimers.setTimer(minutes * 60); ClockTimers.toggleTimer(); root.view = "" }

    component Line: Item {
        id: line
        property string icon: ""
        property string label: ""
        property string value: ""
        default property alias tail: tail.data
        width: parent.width; height: root.theme.px(36)
        BarIcon { id: glyph; anchors.verticalCenter: parent.verticalCenter; name: line.icon; size: root.theme.px(17); color: Theme.textSecondary }
        BarText {
            anchors { left: glyph.right; leftMargin: root.theme.px(12); right: said.left; rightMargin: root.theme.px(6); verticalCenter: parent.verticalCenter }
            k: root.k; text: line.label; font.weight: Font.DemiBold; color: Theme.textPrimary; elide: Text.ElideRight
        }
        BarText { id: said; anchors { right: tail.left; rightMargin: root.theme.px(6); verticalCenter: parent.verticalCenter } k: root.k; text: line.value; color: Theme.textSecondary }
        Row { id: tail; anchors { right: parent.right; rightMargin: -root.theme.px(6); verticalCenter: parent.verticalCenter } }
    }
    component Small: BarGlyphButton { iconSize: root.theme.px(15) }
    component Named: Item {
        property string text: ""
        default property alias tail: end.data
        width: parent.width; height: root.theme.px(24)
        Small { id: back; anchors.verticalCenter: parent.verticalCenter; x: -root.theme.px(8); icon: "back"; label: "Back to the clock"; onActivated: root.view = "" }
        BarText { x: root.theme.px(26); height: parent.height; k: root.k; text: parent.text; font.pixelSize: root.theme.fs(15); font.weight: Font.DemiBold; color: Theme.textPrimary }
        Row { id: end; anchors { right: parent.right; rightMargin: -root.theme.px(6); verticalCenter: parent.verticalCenter } }
    }

    // All of it.
    Column {
        visible: root.view === ""
        width: parent.width; spacing: root.gap
        Item {
            width: parent.width; height: root.theme.px(24)
            BarText { height: parent.height; k: root.k; text: "Clock"; font.pixelSize: root.theme.fs(15); font.weight: Font.DemiBold; color: Theme.textPrimary }
            BarText { anchors.right: parent.right; height: parent.height; k: root.k; text: ClockTimers._hStr + ":" + ClockTimers._mStr + ":" + ClockTimers._sec + (ClockTimers._mer !== "" ? " " + ClockTimers._mer : ""); color: Theme.textSecondary }
        }
        Line {
            icon: "timer"; label: "Timer"
            value: ClockState.timerStarted ? ClockState.timerDisplay : ""
            PanelButton { visible: !ClockState.timerStarted; anchors.verticalCenter: parent.verticalCenter; text: "5 min"; label: "Start a timer of 5 minutes"; onActivated: root.start(5) }
            Small { visible: ClockState.timerStarted && ClockState.timerLeft > 0; icon: ClockState.timerRunning ? "pause" : "play"; label: ClockState.timerRunning ? "Pause the timer" : "Go on with the timer"; onActivated: ClockTimers.toggleTimer() }
            Small { visible: ClockState.timerStarted; icon: "close"; label: "Stop the timer"; onActivated: ClockTimers.resetTimer() }
            Small { visible: !ClockState.timerStarted; objectName: "timerMore"; icon: "forward"; label: "Set a timer"; onActivated: root.view = "timer" }
        }
        Line {
            icon: "bell"; label: "Alarm"
            value: root.next ? root.hour(root.next.hour, root.next.minute) : "Off"
            Small { objectName: "alarmMore"; icon: "forward"; label: "Alarms"; onActivated: root.view = "alarms" }
        }
        Line {
            icon: "stopwatch"; label: "Stopwatch"
            value: ClockState.swStarted ? ClockState.swDisplay : ""
            Small { objectName: "stopwatchGo"; icon: ClockState.swRunning ? "pause" : "play"; label: ClockState.swRunning ? "Stop the stopwatch" : "Start the stopwatch"; onActivated: ClockTimers.toggleStopwatch() }
            Small { visible: ClockState.swStarted; icon: "close"; label: "Reset the stopwatch"; onActivated: ClockTimers.resetStopwatch() }
        }
        Column {
            id: busy
            readonly property string update: BarActivity.updating ? UpdateRunService.doing.brief || "Updating" : UpdateStateService.indicator.kind === "restart" ? "Restart to finish" : ""
            visible: busy.update !== "" || ScreenRecService.recording
            width: parent.width
            topPadding: root.theme.px(4)
            Rectangle { width: parent.width; height: 1; color: Theme.outlineSoft }
            Item { width: 1; height: root.theme.px(8) }
            BarText { k: root.k; text: "In progress"; font.weight: Font.DemiBold; color: Theme.textPrimary; height: root.theme.px(24) }
            Line { visible: busy.update !== ""; height: root.theme.px(26); icon: "update"; label: "System update"; value: busy.update }
            Line { visible: ScreenRecService.recording; height: root.theme.px(26); icon: "record"; label: "Screen recording"; value: ScreenRecService.elapsedDisplay }
        }
    }

    // A timer of any length.
    Column {
        visible: root.view === "timer"
        width: parent.width; spacing: root.theme.px(10)
        Named { text: "Timer" }
        Row {
            spacing: root.theme.px(6)
            Repeater {
                model: [5, 10, 15, 30]
                PanelButton { required property int modelData; text: modelData + " min"; label: "Start a timer of " + modelData + " minutes"; width: (root.width - 2 * root.pad - 3 * root.theme.px(6)) / 4; onActivated: root.start(modelData) }
            }
        }
        TimeInput { id: long; anchors.horizontalCenter: parent.horizontalCenter }
        PanelButton {
            objectName: "timerStart"
            width: parent.width; tone: "go"; text: "Start"
            interactive: long.hours * 60 + long.minutes > 0
            onActivated: { const m = long.hours * 60 + long.minutes; long.initialize(0, 0); root.start(m) }
        }
    }

    Column {
        visible: root.view === "alarms"
        width: parent.width; spacing: root.theme.px(8)
        Named {
            text: "Alarms"
            Small { objectName: "alarmNew"; icon: root.adding ? "close" : "plus"; label: root.adding ? "No new alarm" : "New alarm"; onActivated: root.adding = !root.adding }
        }
        TimeInput { id: newAlarm; visible: root.adding; anchors.horizontalCenter: parent.horizontalCenter }
        PanelButton {
            objectName: "alarmAdd"
            visible: root.adding
            width: parent.width; tone: "go"; text: "Add"; label: "Add the alarm"
            onActivated: { ClockTimers._addAlarm(newAlarm.hours, newAlarm.minutes); root.adding = false }
        }
        PanelList {
            visible: !root.adding
            width: parent.width
            most: root.theme.px(150)
            spacing: 0
            Repeater {
                // By id: a change moves nothing, and the focus stays where it is.
                model: ScriptModel { values: ClockTimers._alarms.map(a => a.id) }
                Item {
                    id: alarm
                    required property int modelData
                    property var it: ({ hour: 0, minute: 0, enabled: false })
                    readonly property var _now: ClockTimers._alarms.find(a => a.id === alarm.modelData)
                    on_NowChanged: if (alarm._now) alarm.it = alarm._now
                    Component.onCompleted: if (alarm._now) alarm.it = alarm._now
                    readonly property string at: root.hour(alarm.it.hour, alarm.it.minute)
                    width: parent ? parent.width : 0; height: root.theme.px(38)
                    BarText { height: parent.height; k: root.k; text: alarm.at; font.pixelSize: root.theme.fs(15); font.weight: Font.DemiBold; color: alarm.it.enabled ? Theme.textPrimary : Theme.textTertiary }
                    PanelSwitch { anchors { right: bin.left; rightMargin: root.theme.px(6); verticalCenter: parent.verticalCenter } label: "Alarm at " + alarm.at; checked: alarm.it.enabled; onToggled: ClockTimers._toggleAlarm(alarm.modelData) }
                    Small { id: bin; anchors { right: parent.right; verticalCenter: parent.verticalCenter } icon: "trash"; label: "Delete the alarm at " + alarm.at; onActivated: ClockTimers._deleteAlarm(alarm.modelData) }
                }
            }
        }
        BarText { visible: ClockTimers._alarms.length === 0 && !root.adding; k: root.k; text: "No alarms"; font.weight: Font.Normal; color: Theme.textSecondary }
    }
}
