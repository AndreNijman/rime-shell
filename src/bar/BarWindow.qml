import Quickshell
import Quickshell.Wayland
import QtQuick
import "../"
import "../components"
import "../services"
import "state"
import "ink.js" as Ink

// The new top bar (SettingsService.barStyle: drift, floe or thaw), one window
// per output. No background: the sides are ink on the wallpaper, the middle is
// black plates. What today's popups read of a bar (the notch widths, the right
// panel's clock) has the same names as in windows/TopBar.qml.
PanelWindow {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForScreen(root.screen) }
    property string screenName: screen ? screen.name : ""
    property bool placed: false          // BarHost has given it its output

    readonly property int  barHeight: theme.px(root.style.bar)
    // The output's width. Under a fullscreen window the bar is unmapped and its
    // own width is a window's default, not the screen's, and what opens then (a
    // notification, a panel by its keys) is placed by what follows from this.
    readonly property real outW: root.backingWindowVisible || !root.screen ? root.width : root.screen.width
    readonly property bool shown: !ShellState.focusMode

    // ── What the panels need of the bar (BarPanels.qml) ──────────────────────
    readonly property var  style: plates.s
    readonly property real leftX: left.x
    readonly property real rightX: right.x
    readonly property real leftRoom: left.room
    readonly property var  group: plates.group
    readonly property Item middle: plates
    readonly property var  plate: ({ l: plates.group.x0, r: plates.group.x3, y: root.style.y * theme.scale, h: root.style.h * theme.scale })
    // The least a panel hung from that side is wide: it covers all its icons.
    function sideWidth(kind) { return (kind === "right" ? right.width + right.anchors.rightMargin : left.width + left.anchors.leftMargin) + theme.px(14) }
    function _button(from, name) {
        for (const c of from.children) {
            if (c.objectName === name) return c
            const d = root._button(c, name)
            if (d) return d
        }
        return null
    }
    // One of the plates' own pieces, by its objectName (barTime, barCover, barTitle).
    function part(name) { return root._button(plates, name) }
    // The middle of an icon, or of the outermost one when it is not there.
    function iconX(name, kind) {
        const b = name ? root._button(kind === "left" ? left : right, name) : null
        return b && b.visible && b.width > 0 ? b.mapToItem(null, b.width / 2, 0).x
             : kind === "left" ? theme.px(31) : root.outW - theme.px(32)
    }
    // A click at x, y that another window caught: true if it was on an icon.
    function press(x, y) {
        if (!root.shown || y >= root.barHeight) return false
        const find = it => {
            for (let i = it.children.length - 1; i >= 0; i--) {
                const c = it.children[i]
                if (!c.visible) continue
                const p = c.mapFromItem(null, x, y)
                if (c.activated !== undefined && c.interactive && p.x >= 0 && p.y >= 0 && p.x < c.width && p.y < c.height) return c
                const d = find(c)
                if (d) return d
            }
            return null
        }
        const hit = find(left) || find(right) || find(plates)
        if (!hit) return false
        hit.activated()
        return true
    }
    property bool _used: false
    readonly property bool _wants: BarState.key !== "" && BarState.screen === root.screenName
    on_WantsChanged: if (root._wants) root._used = true
    Connections { target: BarState; function onAimingChanged() { if (BarState.aiming) root._used = true } }
    // Prewarm the panels window shortly after startup so the first open is instant.
    Timer { interval: 1500; running: root.placed && !root._used; onTriggered: root._used = true }
    readonly property var panels: panelsLoader.item
    LazyLoader { active: BarState.aiming; BarAim { bar: root } }
    LazyLoader { id: panelsLoader; active: root._used; BarPanels { bar: root } }
    // A notification grows out of the clock's plate, in a window of its own: it
    // also shows over a fullscreen window, as today's does.
    property bool _told: false
    readonly property var message: messageLoader.item
    LazyLoader { id: messageLoader; active: root._told; BarMessage { bar: root } }
    Connections { target: NotificationService; function onLastToastChanged() { root._tell() } }
    onPlacedChanged: root._tell()
    function _tell() { if (root.placed && NotificationService.lastToast) root._told = true }
    readonly property bool solid: plates.s.solid

    color: "transparent"
    anchors { top: true; left: true; right: true }
    // The shade runs on a little below the bar; windows start under the bar.
    implicitHeight: theme.px(root.style.bar + 20)
    exclusiveZone: root.shown ? Math.max(root.barHeight, root.theme.exclusionGap) : 0

    // Unmapped under a fullscreen window, as the classic bar is.
    visible: root.placed && (!ShellState.fullscreenCovers(root.screenName)
             || root.rightLife.mapped && root.rightPane !== "toast")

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
        outW: root.outW; outH: root.screen ? root.screen.height : 0
        barH: root.barHeight
        sideW: root.theme.px(330); midW: root.theme.px(460)
    }
    function _ink(j) { return j.dark ? Ink.DARK : Ink.LIGHT }

    Item {
        width: root.outW; height: parent.height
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
            objectName: "barMiddleShade"
            // As wide as the group is now, not as it will be: what still moves stays on it.
            width: Math.round(Ink.middle(plates.group.x3 - plates.group.x0, root.theme.scale))
            judgement: ink.inkMiddle; side: "middle"
        }

        BarLeft {
            id: left
            objectName: "barLeft"
            anchors { left: parent.left; leftMargin: root.theme.px(14) }
            screenName: root.screenName
            onLight: ink.inkLeft.dark
            ink: root._ink(ink.inkLeft)
            room: (root.outW - plates.groupWidth) / 2 - plates.flare - root.theme.px(14)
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

    readonly property string rightWanted: Popups.notificationsOpen && !Popups.barPanels.notifications ? "notifications"
                                        : Popups.networkOpen && !Popups.barPanels[Popups.networkPage || "wifi"] ? "network"
                                        : Popups.audioOpen && !Popups.barPanels.sound     ? "audio"
                                        : Popups.batteryOpen && !Popups.barPanels.battery ? "battery"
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
