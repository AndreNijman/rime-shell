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
// group stays centred while it changes. A side plate comes out of the clock's
// and goes back into it. Text is up only where all of it fits: it comes when its
// plate is wide enough, and a plate waits with closing until its text has gone.
// While a level changes the clock's plate shows it instead of the time.
Item {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    required property string screenName
    required property color  ink          // for a style whose clock stands on the wallpaper

    readonly property real k: root.theme.scale
    readonly property var  s: BarState.style

    // Volume, brightness and the microphone (OsdState), on the output in use.
    // The contents once more, white and without plates, on the black of what
    // grows out of them (BarMessage).
    // A picture of the bar (BarPicture): the sound's bars are asked for by the real
    // one, and there is always a plate beside the clock, so that its cut can be seen.
    property bool picture: false
    property var of: null                // …of these plates, moving exactly with them
    readonly property bool copy: root.of !== null
    readonly property bool black: root.s.solid || root.copy
    readonly property bool levelHere: !root.copy && OsdState.showing && OsdState.inNotch && root.visible
                                      && (CompositorService.focusedOutput === "" || CompositorService.focusedOutput === root.screenName)
    readonly property bool leftHere:  BarActivity.music || root.picture
    readonly property bool rightHere: BarActivity.first !== ""
    readonly property SpringFollower _clock: SpringFollower { role: "plate"; target: root.levelHere || !_levelUp.gone ? level.implicitWidth + 2 * root._aside : clock.want }
    readonly property SpringFollower _left:  SpringFollower { role: "plate"; target: root.leftHere || !_leftUp.gone ? root._leftRoom : 0 }
    readonly property SpringFollower _right: SpringFollower { role: "plate"; target: root.rightHere || !_rightUp.gone ? root._rightRoom : 0 }
    readonly property real _leftRoom:  Plates.room(root.s, music.implicitWidth, root.k)
    readonly property real _rightRoom: Plates.room(root.s, doing.implicitWidth, root.k)
    // How much of its padding a plate may still lack when its text comes.
    readonly property real _slack: (root.s.solid ? root.s.pad - 2 : root.s.pad + 4) * root.k
    BarFade { id: _leftUp;  on: root.leftHere && !music.changing && root._left.value >= root._leftRoom - root._slack }
    BarFade { id: _rightUp; on: root.rightHere && !doing.changing && root._right.value >= root._rightRoom - root._slack }
    BarFade { id: _dateUp;  on: clock.full && root._clock.value >= clock.whole - (root.s.clockPad - 2) * root.k }
    // The time goes, the plate widens, the level comes; and back the same way.
    BarFade { id: _timeUp;  on: !root.levelHere && _levelUp.gone && (root.s.solid || !root._plated) }
    BarFade { id: _levelUp; on: root.levelHere && _timeUp.gone && (root.s.solid || _plateUp.value === 1) && root._clock.value >= level.implicitWidth + 2 * root._aside - 12 * root.k }
    // Thaw's clock has no plate. A level brings one: it darkens behind the time
    // at the clock's own size, widens, and goes back before it clears.
    property bool _plated: false
    function _plate() {
        if (root.levelHere) root._plated = true
        else if (_levelUp.gone && root._clock.value <= clock.want + 1) root._plated = false
    }
    onLevelHereChanged: root._plate()
    Connections { target: _levelUp; function onGoneChanged() { root._plate() } }
    Connections { target: root._clock; function onValueChanged() { root._plate() } }
    BarFade { id: _plateUp; on: root._plated }
    // Thaw's level stands clear of what is beside it: its plate has shoulders there.
    readonly property real _aside: root.s.solid ? 0 : 14 * root.k
    readonly property real _shoulder: root._aside > 0 ? root._aside * Math.max(0, Math.min(1, (root._clock.value - clock.want) / (2 * root._aside))) : 0
    readonly property bool still: !root._clock.running && !root._left.running && !root._right.running && !_leftUp.running && !_rightUp.running
                                  && !_dateUp.running && !_timeUp.running && !_levelUp.running && !_plateUp.running
    // How far each is up; a copy goes by the one it is of.
    readonly property real leftUp:  root.of ? root.of.leftUp  : _leftUp.value
    readonly property real rightUp: root.of ? root.of.rightUp : _rightUp.value
    readonly property real timeUp:  root.of ? root.of.timeUp  : _timeUp.value
    readonly property real dateUp:  root.of ? root.of.dateUp  : _dateUp.value
    readonly property var group: root.of ? root.of.group : Plates.layout(root.s, root.width / 2, root._clock.value, root._left.value, root._right.value, root.k)
    readonly property string drawn: groupPath.path     // what is on the screen (tests)
    readonly property real groupWidth: root._clock.target + root._left.target + root._right.target
    readonly property int  flare: Math.ceil(root.s.flare * root.k)

    height: root.theme.px(root.s.bar)

    Shape {
        objectName: "barPlates"
        anchors.fill: parent
        visible: root.s.solid && !root.copy
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            fillColor: Theme.background
            PathSvg { id: groupPath; path: root.s.solid ? Plates.group(root.s, root.group, root.k) : "" }
        }
    }
    // Thaw's, for a level.
    Shape {
        objectName: "barLevelPlate"
        anchors.fill: parent
        opacity: root.s.solid ? 0 : _plateUp.value
        visible: opacity > 0
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            fillColor: Theme.background
            PathSvg { path: root.s.solid || _plateUp.value <= 0 ? "" : Plates.path({ l: root.group.x1 + root._shoulder, r: root.group.x2 - root._shoulder, cutL: 0, cutR: 0, flareL: root.flare, flareR: root.flare }, 0, root.s.h * root.k, root.s.bar * root.k, root.s.r * root.k, 0, root.k) }
        }
    }
    // What is beside the clock.
    component Side: Item {
        id: side
        required property bool atLeft
        x: side.atLeft ? root.group.x0 : root.group.x2 + root.group.gapR
        width: Math.max(0, side.atLeft ? root.group.x1 - root.group.gapL - root.group.x0 : root.group.x3 - side.x)
        height: root.height
        opacity: side.atLeft ? root.leftUp : root.rightUp
        visible: opacity > 0
    }
    Side {
        objectName: "barLeftPlate"
        atLeft: true
        BarMusic {
            id: music
            title: root.picture ? "Music" : ""      // until there is some
            copy: root.copy || root.picture
            up: root.leftUp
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
        atLeft: false
        BarDoing {
            id: doing
            up: root.rightUp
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
    readonly property real _middle: root.theme.px(root.s.y + root.s.h / 2 - root.s.bar / 2)
    Item {
        objectName: "barLevelClip"
        x: root.group.x1 + root._shoulder
        width: Math.max(0, root.group.x2 - root.group.x1 - 2 * root._shoulder)
        height: root.height
        visible: level.opacity > 0
        BarLevel {
            id: level
            objectName: "barLevel"
            shown: root.levelHere
            x: Math.round((parent.width - width) / 2)
            y: root._middle
            width: implicitWidth; height: root.height
            opacity: _levelUp.value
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
        // The date's room comes and goes with the plate's width, and the time
        // keeps its place beside it.
        readonly property bool full: clock.alone && SettingsService.clockShowDate
        readonly property real whole: 2 * clock.pad + time.implicitWidth + clock._more
        readonly property real want: clock.full || !_dateUp.gone ? clock.whole : clock.whole - clock._more
        readonly property real _more: clock.gap + date.implicitWidth
        property bool _dated: clock.full
        onFullChanged: if (clock.full || Motion.reduced) clock._dated = clock.full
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
                id: date
                objectName: "barDate"
                k: root.k
                x: face.dateRoom - clock._more
                height: parent.height
                opacity: root.timeUp * root.dateUp
                visible: opacity > 0 && (!Motion.reduced || clock._dated)
                text: Time.format("ddd d MMM")
                font.weight: Font.Normal
                color: root.black ? Theme.textSecondary : clock.ink
            }
            BarText {
                id: time
                objectName: "barTime"
                k: root.k
                x: face.dateRoom
                height: parent.height
                opacity: root.timeUp
                text: Time.clock(SettingsService.clockSeconds)
                font.pixelSize: root.theme.fs(14)
                font.weight: 650
                color: clock.ink
            }
        }
    }
}
