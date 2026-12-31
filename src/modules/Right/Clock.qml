import QtQuick
import "../../"
import "../../components"
import "../../services"

// Bar clock. A click opens the calendar: the Dashboard's Home tab, on this
// bar's screen, where the calendar card is. Seconds and the date are settings
// (Settings → Layout & Behavior → Clock); they used to be a left and a right
// click that toggled them, which nothing on screen said and every shell start
// forgot.
//
// The text is a plain binding on the shared Time singleton rather than a local
// 1 Hz Timer writing into `text`. Seconds are the only thing that needs a
// per-second tick, so only the seconds setting holds a ref on Time's
// second-precision clock; without it the whole shell wakes once a minute, on
// the minute, instead of once a second forever.
Text {
    id: clock
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }   // P1-040: this output's sizes


    // This bar's output, so the calendar opens where it was asked for.
    property string screenName: ""

    // Only the seconds display needs second-precision ticks.
    ServiceRef {
        service: Time
        active: SettingsService.clockSeconds
    }

    text: (SettingsService.clockShowDate ? Time.format("ddd d MMM") + "  " : "")
          + Time.clock(SettingsService.clockSeconds)   // 12 or 24 h: SettingsService.clockFormat
    // 14 / 600 / tabular figures in the UI face (brief §C.4, §D.4): the bar's
    // anchor, calm — not mono (mono is for telemetry inside panels), and no
    // accent on hover (the accent in the bar means "open").
    color: Theme.textPrimary
    font.family: Theme.fontUi
    font.weight: Font.DemiBold
    font.features: { "tnum": 1 }
    anchors.verticalCenter: parent.verticalCenter
    font.pixelSize: theme.fs(14)
    // The gap between groups is 12 (cluster | clock | bell); the row's is 8.
    leftPadding: theme.px(4)
    rightPadding: 0

    function openCalendar() {
        const here = clock.screenName !== "" ? clock.screenName : IpcManager.focusedScreenName()
        if (Popups.dashboardOpen && Popups.dashboardPage === "home" && Popups.dashboardScreen === here) {
            Popups.dashboardOpen = false
            return
        }
        Popups.closeAll()
        Popups.dashboardScreen = here
        Popups.dashboardPage = "home"
        Popups.dashboardOpen = true
    }

    Accessible.role: Accessible.Button
    // Without the seconds even when they are shown: a name that changed every
    // second would have a screen reader announce the clock once a second.
    Accessible.name: "Clock, "
        + (SettingsService.clockShowDate ? Time.format("ddd d MMM") + ", " : "")
        + Time.clock(false) + ". Open the calendar"
    Accessible.onPressAction: if (!LockState.sealed) clock.openCalendar()

    HoverHandler { id: clockHov; cursorShape: Qt.PointingHandCursor }
    MouseArea {
        anchors.fill: parent
        onClicked: clock.openCalendar()
    }

    BarTooltip {
        target: clock
        text: KeybindService.hint("Calendar", "dashboard-home")
        shown: clockHov.hovered && !Popups.dashboardOpen
    }
}
