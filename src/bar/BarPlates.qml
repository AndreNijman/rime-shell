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
    // The contents once more, white and without plates, on the black of what
    // grows out of them (BarMessage).
    property var of: null                // …of these plates, moving exactly with them
    readonly property bool copy: root.of !== null
    readonly property bool black: root.s.solid || root.copy
    readonly property bool levelHere: !root.copy && OsdState.showing && OsdState.inNotch && root.visible
                                      && (CompositorService.focusedOutput === "" || CompositorService.focusedOutput === root.screenName)
    readonly property bool leftHere:  BarActivity.music
    readonly property bool rightHere: BarActivity.first !== ""
    readonly property SpringFollower _clock: SpringFollower { role: "plate"; target: root.levelHere ? level.implicitWidth + 2 * root._aside : clock.want }
    // Thaw's level stands clear of what is beside it: its plate has shoulders there.
    readonly property real _aside: root.s.solid ? 0 : 14 * root.k
    readonly property SpringFollower _left:  SpringFollower { role: "plate"; target: root.leftHere ? Plates.room(root.s, music.implicitWidth, root.k) : 0 }
    readonly property SpringFollower _right: SpringFollower { role: "plate"; target: root.rightHere ? Plates.room(root.s, doing.implicitWidth, root.k) : 0 }
    // How far the clock's own plate is there: always, but in Thaw only for a level.
    readonly property SpringFollower _tall:  SpringFollower { role: "plate"; epsilon: 0.004; target: root.s.solid || root.levelHere ? 1 : 0 }
    function plate(id) { return root.group.plates.find(p => p.id === id) || null }
    readonly property var group: root.of ? root.of.group : Plates.layout(root.s, root.width / 2, root._clock.value, root._left.value, root._right.value, root.k)
    readonly property real groupWidth: root._clock.target + root._left.target + root._right.target
    readonly property int  flare: Math.ceil(root.s.flare * root.k)

    height: root.theme.px(36)

    Shape {
        objectName: "barPlates"
        anchors.fill: parent
        visible: root.s.solid && !root.copy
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
            PathSvg { path: root.s.solid || root._tall.value <= 0.01 ? "" : Plates.path({ l: root.group.x1 + root._aside, r: root.group.x2 - root._aside, cutL: 0, cutR: 0, flareL: root.flare, flareR: root.flare }, 0, Math.max(0.1, root._tall.value * root.s.h * root.k), 36 * root.k, root.s.r * root.k) }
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
        objectName: "barLeftPlate"
        where: "left"
        BarMusic {
            id: music
            copy: root.copy
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: root._middle
            x: root.s.pad * root.k
            width: implicitWidth
            minWidth: 0
            plain: root.s.solid
            ink: root.black ? Theme.textPrimary : root.ink
            seen: !ShellState.fullscreenCovers(root.screenName) && !ShellState.focusMode
            onActivated: root.openCalendar()
        }
    }
    Side {
        id: rightSide
        objectName: "barRightPlate"
        where: "right"
        BarDoing {
            id: doing
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: root._middle
            x: rightSide.width - width - root.s.pad * root.k
            width: implicitWidth
            minWidth: 0
            plain: root.s.solid
            ink: root.black ? Theme.textPrimary : root.ink
            screenName: root.screenName
            onDashboard: root.openCalendar()
        }
    }
    readonly property real _middle: root.theme.px(root.s.y + root.s.h / 2 - 18)
    // The level stands at its finished size too and is uncovered with the
    // clock's plate. The time goes first, then the level comes: never both.
    property real _swap: root.levelHere ? 1 : 0
    Behavior on _swap { MotionFade { role: "fadeIn" } }
    readonly property real _time: Math.max(0, 1 - root._swap / 0.35)
    Item {
        objectName: "barLevelClip"
        x: root.group.x1 + root._aside
        width: Math.max(0, root.group.x2 - root.group.x1 - 2 * root._aside)
        height: root.s.solid ? root.height : root._tall.value * root.s.h * root.k
        clip: true
        visible: level.opacity > 0
        BarLevel {
            id: level
            objectName: "barLevel"
            shown: root.levelHere
            x: Math.round((parent.width - width) / 2)
            y: root._middle
            width: implicitWidth; height: root.height
            opacity: Math.max(0, (root._swap - 0.35) / 0.65)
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
        readonly property bool alone: !root.leftHere && !root.rightHere
        x: Math.round((root.group.x1 + root.group.x2 - width) / 2)
        width: implicitWidth
        pad: root.s.clockPad * root.k
        gap: 9 * root.k
        ink: root.black ? Theme.textPrimary : root.ink
        plain: root.s.solid
        label: "Clock, " + Time.format("ddd d MMM") + ", " + Time.clock(false) + ". Open the calendar"
        tip: Popups.dashboardOpen ? "" : KeybindService.hint("Calendar", "dashboard-home")
        onActivated: root.openCalendar()
        ServiceRef { service: Time; active: SettingsService.clockSeconds }
        // The date is uncovered by the plate as it widens and covered as it
        // narrows; the time keeps its place beside it.
        readonly property bool full: clock.alone && (root.s.solid || SettingsService.clockShowDate)
        readonly property real want: 2 * clock.pad + time.implicitWidth + (clock.full ? clock._more : 0)
        readonly property real _more: clock.gap + date.implicitWidth
        property bool _dated: clock.full
        onFullChanged: if (clock.full) clock._dated = true
        Connections {
            target: root._clock
            function onRunningChanged() { if (!root._clock.running) clock._dated = clock.full }
        }
        Component.onCompleted: clock._dated = clock.full
        minWidth: 0
        Item {
            id: face
            readonly property real room: root.group.x2 - root.group.x1 - 2 * clock.pad - time.implicitWidth
            readonly property real dateRoom: clock._dated ? Math.max(0, Math.min(clock._more, face.room)) : 0
            width: time.implicitWidth + face.dateRoom
            height: root.theme.px(root.s.h)
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: root._middle
            BarText {
                id: time
                objectName: "barTime"
                k: root.k
                height: parent.height
                opacity: root._time
                text: Time.clock(SettingsService.clockSeconds)
                font.pixelSize: root.theme.fs(14)
                font.weight: 650
                color: clock.ink
            }
            BarText {
                id: date
                objectName: "barDate"
                k: root.k
                x: time.implicitWidth + clock.gap
                height: parent.height
                opacity: root._time * Math.max(0, face.dateRoom / clock._more * 2 - 1)
                visible: opacity > 0
                text: Time.format(SettingsService.clockShowDate ? "ddd d MMM" : "ddd d")
                font.weight: Font.Normal
                color: root.black ? Theme.textSecondary : clock.ink
            }
        }
    }
}
