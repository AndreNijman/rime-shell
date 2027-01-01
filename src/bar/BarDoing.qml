import QtQuick
import Quickshell
import "../"
import "../services"
import "../components/controls"
import "state"

// The most important thing going on, beside the clock (BarActivity). Anything
// that changes its width waits until what stands there has faded (BarPlates:
// `up`, `changing`); a clock that ticks does not. While its plate closes it goes
// on saying what it said last.
BarButton {
    id: root
    objectName: "barDoing"
    property string what: ""
    property string text: ""
    property int    dots: 0
    property real up: 0
    property bool changing: false
    function _text(id) {
        return ({
            record: ScreenRecService.elapsedDisplay, update: "Updating",
            install: LiveActivityService.installLabel,
            download: LiveActivityService.downloadLabel,
            timer: ClockState.timerDisplay, stopwatch: ClockState.swDisplay,
            agent: AgentService.attentionCount > 0
                ? AgentService.attentionCount + " waiting"
                : AgentService.liveCount + (AgentService.liveCount === 1 ? " agent" : " agents"),
            voice: PushToTalkService.indicatorLabel, touchpad: TouchpadService.name
        })[id] || ""
    }
    readonly property string _now: BarActivity.first + "|" + BarActivity.others + "|" + root._text(BarActivity.first)
    on_NowChanged: Qt.callLater(root._follow)      // once all of it is known
    Component.onCompleted: root._follow()
    function _follow() {
        const id = BarActivity.first
        if (id === "") return
        const ticks = id === root.what && root.bold && BarActivity.others === root.dots
        if (root.up < 0.02 || ticks) root._put()
        else if (id !== root.what || BarActivity.others !== root.dots || root._text(id) !== root.text) root.changing = true
    }
    function _put() {
        if (BarActivity.first === "") return
        root.what = BarActivity.first
        root.dots = BarActivity.others
        root.text = root._text(root.what)
    }
    onUpChanged: if (root.changing && root.up < 0.02) { root._put(); settled.restart() }
    Timer { id: settled; interval: 40; onTriggered: root.changing = false }     // the row has its new width by then
    readonly property bool bold: ["record", "timer", "stopwatch"].includes(root.what)
    readonly property bool agentAttention: root.what === "agent" && AgentService.attentionCount > 0
    readonly property bool hot: root.what === "record" || root.what === "voice" && PushToTalkService.micOpen
                                || root.what === "timer" && BarActivity.timerUrgent
    readonly property bool paused: root.what === "timer" && !ClockState.timerRunning || root.what === "stopwatch" && !ClockState.swRunning

    gap: root.theme.px(9)
    pad: 0
    label: ({
        record: "Recording the screen" + (BarState.panels.record ? ". Open the recorder" : ". Stop"),
        update: "Rime is being updated",
        install: LiveActivityService.installLabel + ". Open settings",
        download: LiveActivityService.downloadLabel + ". Open Downloads",
        timer: "Timer" + (root.paused ? ", paused" : ""),
        stopwatch: "Stopwatch" + (root.paused ? ", paused" : ""),
        agent: root.text + ". Open agents",
        voice: root.text + ". Stop",
        touchpad: "The phone " + root.text + " is this computer's touchpad. Stop"
    })[root.what] || ""
    tip: root.label + (root.dots > 0 ? ". " + root.dots + " more" : "")
    interactive: root.what !== "update"
    onActivated: {
        if (root.what === "voice") PushToTalkService.toggle()
        else if (root.what === "touchpad") TouchpadService.stop()
        else if (root.what === "record" && !BarState.panels.record) ScreenRecService.stopRecording()
        else if (root.what === "record") { const up = Popups.barPanel === "record"; Popups.closeAll(); BarState.asked = root.screenName; if (!up) Popups.barPanel = "record" }
        else if (root.what === "install") { Popups.closeAll(); Quickshell.execDetached(["rime-settings", LiveActivityService.installVerb === "update" ? "updates" : "desktops"]) }
        else if (root.what === "download") LiveActivityService.openDownloads()
        else if (root.what === "agent") { Popups.dashboardPage = "agents"; root.dashboard() }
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
        name: ({ update: "update", install: "download", download: "download", timer: "timer", stopwatch: "stopwatch", agent: "agent", voice: "mic", touchpad: "phone" })[root.what] || ""
        color: root.hot && root.plain ? Theme.danger
             : root.agentAttention && root.plain ? Theme.attention
             : root.what === "agent" && root.plain ? Theme.info
             : root.paused ? Theme.textSecondary : root.ink
    }
    BarText {
        k: root.theme.scale
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, root.theme.px(170))
        elide: Text.ElideRight
        text: root.text
        font.family: root.bold ? Theme.fontMono : Theme.fontUi
        font.weight: root.bold ? Font.DemiBold : Font.Medium
        color: root.hot && root.plain && root.what !== "record" ? Theme.danger
             : root.agentAttention && root.plain ? Theme.attention
             : root.paused && root.plain ? Theme.textSecondary : root.ink
    }
    Row {
        visible: root.dots > 0
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.theme.px(3)
        Repeater {
            model: root.dots
            Rectangle { width: root.theme.px(4); height: width; radius: width / 2; color: root.plain ? Theme.textSecondary : root.ink }
        }
    }
}
