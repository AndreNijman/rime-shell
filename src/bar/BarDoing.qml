import QtQuick
import "../"
import "../services"
import "../components/controls"
import "state"

// The most important thing going on, beside the clock (BarActivity). When it
// changes, the one before fades first: never two at once.
BarButton {
    id: root
    objectName: "barDoing"
    readonly property string wanted: BarActivity.first
    property string what: ""             // the one shown; stays while the plate slides away
    onWantedChanged: root._next()
    Component.onCompleted: root._next()
    function _next() {
        if (root.wanted === "" || root.wanted === root.what) return
        if (root.what === "" || !root.visible || Motion.reduced) { root.what = root.wanted; return }
        swap.restart()
    }
    SequentialAnimation {
        id: swap
        NumberAnimation { target: root; property: "opacity"; to: 0; duration: Motion.fadeOut }
        ScriptAction { script: if (root.wanted !== "") root.what = root.wanted }
        NumberAnimation { target: root; property: "opacity"; to: 1; duration: Motion.fadeIn }
    }

    // While its plate slides away it goes on saying what it said last.
    property string text: ""
    on_NowChanged: Qt.callLater(root._say)      // once BarActivity knows it too
    onWhatChanged: Qt.callLater(root._say)
    Connections { target: BarActivity; function onDoingChanged() { Qt.callLater(root._say) } }
    function _say() { if (BarActivity.doing.includes(root.what)) root.text = root._now }
    readonly property string _now: ({
        record: ScreenRecService.elapsedDisplay, update: "Updating",
        timer: ClockState.timerDisplay, stopwatch: ClockState.swDisplay,
        voice: PushToTalkService.indicatorLabel, touchpad: TouchpadService.name
    })[root.what] || ""
    readonly property bool bold: ["record", "timer", "stopwatch"].includes(root.what)
    readonly property bool hot: root.what === "record" || root.what === "voice" && PushToTalkService.micOpen
                                || root.what === "timer" && BarActivity.timerUrgent
    readonly property bool paused: root.what === "timer" && !ClockState.timerRunning || root.what === "stopwatch" && !ClockState.swRunning

    gap: root.theme.px(9)
    pad: 0
    label: ({
        record: "Recording the screen, " + root.text + (BarState.panels.record ? ". Open the recorder" : ". Stop"),
        update: "Rime is being updated",
        timer: "Timer, " + root.text + (root.paused ? ", paused" : ""),
        stopwatch: "Stopwatch, " + root.text + (root.paused ? ", paused" : ""),
        voice: root.text + ". Stop",
        touchpad: "The phone " + root.text + " is this computer's touchpad. Stop"
    })[root.what] || ""
    tip: root.label + (BarActivity.others > 0 ? ". " + BarActivity.others + " more" : "")
    interactive: root.what !== "update"
    onActivated: {
        if (root.what === "voice") PushToTalkService.toggle()
        else if (root.what === "touchpad") TouchpadService.stop()
        else if (root.what === "record" && !BarState.panels.record) ScreenRecService.stopRecording()
        else if (root.what === "record") { const up = Popups.barPanel === "record"; Popups.closeAll(); BarState.asked = root.screenName; if (!up) Popups.barPanel = "record" }
        else root.dashboard()
    }
    property string screenName: ""
    signal dashboard()

    Rectangle {
        visible: root.what === "record"
        anchors.verticalCenter: parent.verticalCenter
        width: root.theme.px(9); height: width; radius: width / 2
        color: Theme.danger
    }
    BarIcon {
        visible: root.what !== "record"
        anchors.verticalCenter: parent.verticalCenter
        size: root.theme.px(17)
        name: ({ update: "update", timer: "timer", stopwatch: "stopwatch", voice: "mic", touchpad: "phone" })[root.what] || ""
        color: root.hot && root.plain ? Theme.danger : root.paused ? Theme.textSecondary : root.ink
    }
    BarText {
        k: root.theme.scale
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, root.theme.px(170))
        elide: Text.ElideRight
        text: root.text
        font.weight: root.bold ? Font.DemiBold : Font.Medium
        color: root.hot && root.plain && root.what !== "record" ? Theme.danger : root.paused && root.plain ? Theme.textSecondary : root.ink
    }
    Row {
        visible: BarActivity.others > 0
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.theme.px(3)
        Repeater {
            model: BarActivity.others
            Rectangle { width: root.theme.px(4); height: width; radius: width / 2; color: root.plain ? Theme.textSecondary : root.ink }
        }
    }
}
