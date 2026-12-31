import QtQuick
import QtQuick.Shapes
import "../"
import "../components"
import "../services"
import "state"
import "plates.js" as Plates

// The middle of the bar: the black plate with the clock, in one of three
// shapes (plates.js), with the music on its left and the most important other
// thing going on at its right. Three springs carry the group (the clock's width
// and the room the side plates take); every edge follows from them, so the
// group stays centred while it changes. A side plate slides out from under the
// clock's; what is on it stands at its finished size and is uncovered.
// While a level changes the clock's plate shows it instead of the time.
Item {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    required property string screenName
    required property color  ink          // for a style whose clock stands on the wallpaper

    readonly property real k: root.theme.scale
    readonly property var  s: Plates.style(SettingsService.barStyle)

    // Volume, brightness and the microphone (OsdState), on the output in use.
    readonly property bool levelHere: OsdState.showing && OsdState.inNotch && root.visible
                                      && (CompositorService.focusedOutput === "" || CompositorService.focusedOutput === root.screenName)
    readonly property bool leftHere:  BarActivity.music
    readonly property bool rightHere: BarActivity.first !== ""
    readonly property SpringFollower _clock: SpringFollower { role: "plate"; target: root.levelHere ? level.implicitWidth : clock.implicitWidth }
    readonly property SpringFollower _left:  SpringFollower { role: "plate"; target: root.leftHere ? Plates.room(root.s, music.implicitWidth, root.k) : 0 }
    readonly property SpringFollower _right: SpringFollower { role: "plate"; target: root.rightHere ? Plates.room(root.s, doing.implicitWidth, root.k) : 0 }
    // How far the clock's own plate is there: always, but in Thaw only for a level.
    readonly property SpringFollower _tall:  SpringFollower { role: "plate"; epsilon: 0.004; target: root.s.solid || root.levelHere ? 1 : 0 }
    function plate(id) { return root.group.plates.find(p => p.id === id) || null }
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
    // Thaw has no plates; a level brings its own, out of the edge.
    Shape {
        anchors.fill: parent
        visible: !root.s.solid && root._tall.value > 0.01
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            fillColor: Theme.background
            PathSvg { path: root.s.solid || root._tall.value <= 0.01 ? "" : Plates.path({ l: root.group.x1, r: root.group.x2, cutL: 0, cutR: 0, flareL: root.flare, flareR: root.flare }, 0, Math.max(0.1, root._tall.value * root.s.h * root.k), 36 * root.k, root.s.r * root.k) }
        }
    }
    // What is beside the clock, uncovered as its plate comes out.
    component Side: Item {
        id: side
        required property string where
        readonly property var plate: root.plate(side.where)
        x: side.plate ? side.plate.l : 0
        width: side.plate ? Math.max(0, side.plate.r - side.plate.l) : 0
        height: root.height
        clip: true
        visible: side.plate !== null && width > 1
    }
    Side {
        where: "left"
        BarMusic {
            id: music
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: root._middle
            x: root.s.pad * root.k
            width: implicitWidth
            minWidth: 0
            plain: root.s.solid
            ink: root.s.solid ? Theme.textPrimary : root.ink
            seen: !ShellState.fullscreenCovers(root.screenName) && !ShellState.focusMode
            onActivated: root.openCalendar()
        }
    }
    Side {
        id: rightSide
        where: "right"
        BarDoing {
            id: doing
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: root._middle
            x: rightSide.width - width - root.s.pad * root.k
            width: implicitWidth
            minWidth: 0
            plain: root.s.solid
            ink: root.s.solid ? Theme.textPrimary : root.ink
            screenName: root.screenName
            onDashboard: root.openCalendar()
        }
    }
    readonly property real _middle: root.theme.px(root.s.y + root.s.h / 2 - 18)
    BarLevel {
        id: level
        shown: root.levelHere
        x: Math.round((root.group.x1 + root.group.x2 - width) / 2)
        width: implicitWidth; height: root.height
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: root._middle
        opacity: root.levelHere ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { MotionFade { role: root.levelHere ? "fadeIn" : "fadeOut" } }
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
        readonly property bool alone: !root.leftHere && !root.rightHere
        x: Math.round((root.group.x1 + root.group.x2 - width) / 2)
        width: implicitWidth
        opacity: root.levelHere ? 0 : 1
        Behavior on opacity { MotionFade { role: root.levelHere ? "fadeOut" : "fadeIn" } }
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
            anchors.verticalCenterOffset: root._middle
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
            anchors.verticalCenterOffset: root._middle
            text: Time.format(SettingsService.clockShowDate ? "ddd d MMM" : "ddd d")
            font.weight: Font.Normal
            color: root.s.solid ? Theme.textSecondary : clock.ink
        }
    }
}
