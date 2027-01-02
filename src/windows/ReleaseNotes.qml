import QtQuick
import Quickshell
import Quickshell.Wayland
import "../"
import "../components"
import "../components/config"
import "../nexus"
import "../services"

// ─────────────────────────────────────────────────────────────────────────────
// ReleaseNotes — the "What's in this update" window.
//
// Opened from the bar's update menu, Settings → Updates and, after an update,
// by ReleaseService. What it says is on this machine already
// (ReleaseNotesService), so it is there on the first frame, network or not.
//
// It is a window of the shell's like Settings: drag it by its header or with
// SUPER held, a press beside it lets go of the keyboard and it stays, Escape
// and its close button close it. One for the session, built on the first open
// (shell.qml) and unmapped while closed: nothing in it runs then.
//
// Opened by itself after an update (`quiet`) it starts without the keyboard:
// whoever is typing goes on typing.
// ─────────────────────────────────────────────────────────────────────────────
PanelWindow {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForScreen(root.screen) }

    readonly property bool live: ReleaseNotesService.open
    readonly property string screenName: root.screen ? root.screen.name : ""
    // Where it was opened; the first one when that has gone.
    screen: {
        const all = Quickshell.screens
        const want = ReleaseNotesService.screenName
        for (let i = 0; i < all.length; i++) if (all[i].name === want) return all[i]
        return all.length > 0 ? all[0] : null
    }

    DialogLifecycle { id: life; name: "release-notes"; open: root.live }

    color: "transparent"
    // Not over a fullscreen game or film, unless it was just asked for.
    visible: life.mapped && !(root.live && root.away && ShellState.fullscreenCovers(root.screenName))

    anchors.top: true
    anchors.left: true
    anchors.right: true
    anchors.bottom: true
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "rime-release-notes"

    // Beside other windows: it has the keys until somebody presses next to it,
    // and from then on takes only what is pressed on it.
    property bool away: false
    WlrLayershell.keyboardFocus: root.live ? (root.away ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive) : WlrKeyboardFocus.None
    mask: Region { item: !root.live ? null : root.away ? card : content }

    onLiveChanged: root._begin()
    Component.onCompleted: root._begin()
    function _begin() {
        if (!root.live) return
        root.away = ReleaseNotesService.quiet
        root.dragX = 0; root.dragY = 0
        view.toTop()
        view.takeFocus()
    }
    // Another of the shell's surfaces that takes the keyboard gets it.
    Connections { target: Popups; function onAnyOpenChanged() { if (Popups.anyOpen) root.away = true } }
    Connections { target: NexusState; function onOpenChanged() { if (NexusState.open) root.away = true } }
    Connections { target: ReleaseNotesService; function onIdChanged() { view.toTop() } }

    // ── Place ────────────────────────────────────────────────────────────────
    property real dragX: 0
    property real dragY: 0
    readonly property real cardW: Math.min(root.width - theme.px(32), theme.px(760))
    readonly property real cardH: Math.min(root.height - theme.px(72), theme.px(680))
    readonly property real cardX: Math.round((root.width - root.cardW) / 2) + root.dragX
    readonly property real cardY: Math.round((root.height - root.cardH) / 2) + root.dragY
    function dragTo(x, y) {
        const keep = theme.px(160)
        root.dragX = Math.max(keep - root.cardW, Math.min(root.width - keep, x)) - Math.round((root.width - root.cardW) / 2)
        root.dragY = Math.max(0, Math.min(root.height - theme.px(70), y)) - Math.round((root.height - root.cardH) / 2)
    }
    // For SUPER+drag on Hyprland (`on`: said again when its monitor moves).
    readonly property var place: root.live && root.visible ? ({ x: root.cardX, y: root.cardY, w: root.cardW, h: root.cardH, on: [root.screen?.x, root.screen?.y] }) : null
    onPlaceChanged: CompositorService.placeShellWindow("release-notes", "rime-release-notes", root.screen, root.place)
    Component.onDestruction: CompositorService.placeShellWindow("release-notes", "rime-release-notes", null, null)

    Item {
        id: content
        anchors.fill: parent

        MouseArea {
            anchors.fill: parent
            enabled: root.live && !root.away
            acceptedButtons: Qt.AllButtons
            onPressed: root.away = true
        }

        Elevation { target: card; level: "modal"; opacity: card.opacity }
        Rectangle {
            id: card
            x: root.cardX; y: root.cardY
            width: root.cardW; height: root.cardH
            radius: theme.px(20)
            color: Theme.background
            border.width: 1
            border.color: Theme.outlineSoft
            opacity: life.content * life.alpha
            scale: life.cardScale()

            // The header moves it; a press anywhere else stays here.
            MouseArea {
                id: grip
                anchors.fill: parent
                property real _x: 0
                property real _y: 0
                property bool _drags: false
                onPressed: mouse => { grip._drags = mouse.y < view.headerHeight; grip._x = mouse.x; grip._y = mouse.y }
                onPositionChanged: mouse => { if (grip._drags) root.dragTo(root.cardX + mouse.x - grip._x, root.cardY + mouse.y - grip._y) }
            }
            ReleaseNotesView {
                id: view
                anchors { fill: parent; margins: 1 }
                theme: root.theme
                focus: true
                onCloseRequested: ReleaseNotesService.close()
            }
            // The keys back as the press ends, not as it starts: a surface that
            // takes them in the middle of a press can lose the press.
            Item {
                anchors.fill: parent
                PointHandler { acceptedButtons: Qt.AllButtons; onActiveChanged: if (!active && root.live) root.away = false }
            }
            SuperDrag {
                anchors.fill: parent
                ground: content
                enabled: root.live
                onMoved: (x, y) => root.dragTo(x, y)
                onReleased: root.away = false
            }
        }
    }
}
