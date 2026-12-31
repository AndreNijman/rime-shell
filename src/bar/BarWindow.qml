import Quickshell
import Quickshell.Wayland
import QtQuick
import "../"
import "../components"
import "../services"
import "ink.js" as Ink

// The new top bar (SettingsService.barStyle: drift, floe or thaw), one window
// per output. No background: the sides are ink on the wallpaper, the middle is
// black plates. What today's popups read of a bar (the notch widths, the right
// panel's clock) has the same names as in windows/TopBar.qml.
PanelWindow {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForScreen(root.screen) }
    property string screenName: screen ? screen.name : ""

    readonly property int  barHeight: theme.px(36)
    readonly property bool shown: !ShellState.focusMode
    readonly property bool solid: plates.s.solid

    color: "transparent"
    anchors { top: true; left: true; right: true }
    // The shade runs on a little below the bar; windows start under the bar.
    implicitHeight: theme.px(56)
    exclusiveZone: root.shown ? root.barHeight : 0

    // Unmapped under a fullscreen window, as the classic bar is.
    visible: !ShellState.fullscreenCovers(root.screenName)
             || root.rightLife.mapped && root.rightPane !== "toast"

    // Clicks land on what is painted and nowhere else, on every compositor.
    mask: Region {
        Region { x: left.x; y: left.y; width: root.shown ? left.width : 0; height: root.barHeight }
        Region { x: right.x; y: right.y; width: root.shown ? right.width : 0; height: root.barHeight }
        Region {
            x: Math.floor(plates.group.x0) - plates.flare
            y: left.y
            width: root.shown ? Math.ceil(plates.group.x3 - plates.group.x0) + 2 * plates.flare : 0
            height: root.barHeight
        }
    }

    // Caffeine, where the compositor honours it for a bar (windows/TopBar.qml).
    IdleInhibitor { window: root; enabled: ShellState.caffeine }

    BarInk {
        id: ink
        outW: root.width; outH: root.screen ? root.screen.height : 0
        barH: root.barHeight
        sideW: root.theme.px(330); midW: root.theme.px(240)
    }
    function _ink(j) { return j.dark ? Ink.DARK : Ink.LIGHT }

    Item {
        anchors.fill: parent
        opacity: root.shown ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { MotionFade {} }

        BarShade {
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
            width: Math.round(parent.width * (root.solid ? 0.62 : 0.42))
            judgement: ink.inkLeft; side: "left"
        }
        BarShade {
            anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
            width: Math.round(parent.width * (root.solid ? 0.62 : 0.42))
            judgement: ink.inkRight; side: "right"
        }
        BarShade {
            visible: !root.solid
            anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; bottom: parent.bottom }
            width: Math.round(plates.groupWidth + root.theme.px(220))
            judgement: ink.inkMiddle; side: "middle"
        }

        BarLeft {
            id: left
            objectName: "barLeft"
            anchors { left: parent.left; leftMargin: root.theme.px(14) }
            screenName: root.screenName
            onLight: ink.inkLeft.dark
            ink: root._ink(ink.inkLeft)
            room: (root.width - plates.groupWidth) / 2 - plates.flare - root.theme.px(14)
        }
        BarRight {
            id: right
            objectName: "barRight"
            anchors { right: parent.right; rightMargin: root.theme.px(12) }
            screenName: root.screenName
            // On its panel's black, white; on the wallpaper, what reads there.
            onLight: ink.inkRight.dark && !root.rightLife.mapped
            ink: root.rightLife.mapped ? Theme.textPrimary : root._ink(ink.inkRight)
        }
        BarPlates {
            id: plates
            anchors { left: parent.left; right: parent.right; top: parent.top }
            screenName: root.screenName
            ink: root._ink(ink.inkMiddle)
        }
    }

    // ── What the popups read of a bar ────────────────────────────────────────
    readonly property int lWidth: Math.ceil(left.x + left.width)
    readonly property int cWidth: Math.round(plates.group.x3 - plates.group.x0)
    readonly property int rNaturalWidth: Math.ceil(right.width + root.theme.px(24))
    readonly property int rWidth: root.rNaturalWidth

    readonly property string rightWanted: Popups.notificationsOpen ? "notifications"
                                        : Popups.networkOpen       ? "network"
                                        : Popups.audioOpen         ? "audio"
                                        : Popups.batteryOpen       ? "battery"
                                        : root.rightToastShowing   ? "toast" : ""
    property bool   rightToastShowing: false
    property bool   rightHostReady: false
    property string rightPane: ""
    onRightWantedChanged: if (root.rightWanted !== "") root.rightPane = root.rightWanted
    property Item   rightSurface: null
    readonly property SurfaceLifecycle rightLife: SurfaceLifecycle {
        name: "right-panel"
        open:            root.rightWanted !== "" && root.rightHostReady
        resetsFocusRing: root.rightWanted !== "toast"
        enterDuration:   Motion.morphEnter
        exitDuration:    Motion.morphExit
        liquid:          true
        surface:         root.rightSurface
        keepWindow:      true
        parkable:        ShellState.activeFullscreenToplevel === null
    }
    readonly property int rightPaneWidth: root.rightPane === "network"       ? theme.networkPopupWidth + theme.notchRadius
                                        : root.rightPane === "notifications" ? theme.notificationsWidth + theme.notchRadius
                                        : root.rightPane === "audio"         ? theme.px(Popups.audioPage === "mixer" ? 300 : 200) + theme.notchRadius
                                        : root.rightPane === "battery"       ? theme.batteryPopupWidth + theme.notchRadius
                                        : root.rightPane === "toast"         ? theme.notificationToastWidth + theme.notchRadius
                                        : root.rNaturalWidth
    readonly property real rightTargetW: root._rTW.value
    readonly property SpringFollower _rTW: SpringFollower {
        role: "page"
        live: root.rightLife.progress > 0
        target: Math.max(root.rightPaneWidth, root.rNaturalWidth)
    }
}
