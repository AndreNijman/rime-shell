import QtQuick
import QtQuick.Shapes
import "../"
import "../components"
import "../services"
import "plates.js" as Plates

// The middle of the bar: the black plate with the clock, in one of three
// shapes (plates.js). Three springs carry the group (the clock's width and the
// room the side plates take); every edge follows from them, so the group stays
// centred while it changes.
Item {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    required property string screenName
    required property color  ink          // for a style whose clock stands on the wallpaper

    readonly property real k: root.theme.scale
    readonly property var  s: Plates.style(SettingsService.barStyle)

    readonly property SpringFollower _clock: SpringFollower { role: "plate"; target: clock.implicitWidth }
    readonly property SpringFollower _left:  SpringFollower { role: "plate"; target: Plates.room(root.s, 0, root.k) }
    readonly property SpringFollower _right: SpringFollower { role: "plate"; target: Plates.room(root.s, 0, root.k) }
    readonly property var group: Plates.layout(root.s, root.width / 2, root._clock.value, root._left.value, root._right.value, root.k)
    readonly property real groupWidth: root._clock.target + root._left.target + root._right.target
    readonly property int  flare: Math.ceil(root.s.flare * root.k)

    height: root.theme.px(36)

    Shape {
        objectName: "barPlates"
        anchors.fill: parent
        visible: root.s.solid
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            fillColor: Theme.background
            PathSvg { path: root.s.solid ? Plates.group(root.s, root.group, root.k) : "" }
        }
    }

    function openCalendar() {
        const here = root.screenName
        const up = Popups.dashboardOpen && Popups.dashboardPage === "home" && Popups.dashboardScreen === here
        if (up) { Popups.dashboardOpen = false; return }
        Popups.closeAll()
        Popups.dashboardScreen = here
        Popups.dashboardPage = "home"
        Popups.dashboardOpen = true
    }

    BarButton {
        id: clock
        objectName: "barClock"
        readonly property bool alone: root._left.target === 0 && root._right.target === 0
        x: Math.round((root.group.x1 + root.group.x2 - width) / 2)
        width: implicitWidth
        pad: root.s.clockPad * root.k
        gap: 9 * root.k
        ink: root.s.solid ? Theme.textPrimary : root.ink
        plain: root.s.solid
        label: "Clock, " + Time.format("ddd d MMM") + ", " + Time.clock(false) + ". Open the calendar"
        tip: Popups.dashboardOpen ? "" : KeybindService.hint("Calendar", "dashboard-home")
        onActivated: root.openCalendar()
        ServiceRef { service: Time; active: SettingsService.clockSeconds }
        BarText {
            k: root.k
            height: root.theme.px(root.s.h)
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: root.theme.px(root.s.y + root.s.h / 2 - 18)
            text: Time.clock(SettingsService.clockSeconds)
            font.pixelSize: root.theme.fs(14)
            font.weight: 650
            color: clock.ink
        }
        BarText {
            k: root.k
            visible: clock.alone && (root.s.solid || SettingsService.clockShowDate)
            height: root.theme.px(root.s.h)
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: root.theme.px(root.s.y + root.s.h / 2 - 18)
            text: Time.format(SettingsService.clockShowDate ? "ddd d MMM" : "ddd d")
            font.weight: Font.Normal
            color: root.s.solid ? Theme.textSecondary : clock.ink
        }
    }
}
