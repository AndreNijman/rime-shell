import QtQuick
import Quickshell
import Quickshell.Wayland
import "../shapes/fluid"
import "../components"
import "../services/"
import "../"
import "../components/controls"

// ─────────────────────────────────────────────────────────────────────────────
// RightPanel — what pours out of the right notch (UI/UX roadmap v3 Phase 9,
// RIGHT_POUR): the network panel, the notification centre, audio and the
// toast, as panes of ONE surface.
//
// They used to be three windows, each with a sizer tweening its own width and
// height on InOutCubic while the bar tweened the notch on another, so the
// notch and the body it was meant to be joined to drifted apart; switching
// from Network to the centre closed one body while another opened under the
// same notch. Now there is one body and one clock:
//
//   * The clock is TopBar.rightLife. The bar owns it because the bar always
//     exists and this window is built lazily.
//   * The bar's notch does not move. This window draws everything that does —
//     the band the notch widens into, its shoulder out of the strip, a cover
//     over the notch's own bottom-left corner, and the body — so no moving
//     edge is shared between two layer surfaces, whose frames the compositor
//     presents independently. At progress 0 the band is exactly the bar's
//     notch, so the window maps and unmaps without a visible change.
//   * The body is geometry.js's rightPour: anchored right, depth first while a
//     short stem holds to the notch, then a leftward pour whose bottom-left
//     corner trails and bulges before it settles; its bottom-right melts into
//     the screen's right strip.
//   * Content is laid out at its finished place and revealed by the body's
//     clip. It arrives a beat after the body starts and leaves before it.
//   * Changing pane while the panel is up keeps the body open: the width and
//     depth retarget over a page beat and the panes cross-fade.
//
// The window spans the screen. While a pane the user opened is up, its input
// region is ALL of it: the body takes its own clicks and a click anywhere else
// closes the pane (see `grabbing`). For a toast it is the body alone, and
// nothing while it closes, so a closing panel never eats the click that
// follows it.
// ─────────────────────────────────────────────────────────────────────────────
PanelWindow {
    id: root

    // This screen's TopBar. It owns the clock this body runs on.
    required property var anchorWindow
    screen: root.anchorWindow.screen
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForScreen(root.screen) }   // P1-040: this output's sizes

    readonly property SurfaceLifecycle life: root.anchorWindow.rightLife
    readonly property string pane: root.anchorWindow.rightPane

    // ── What is above the body ──────────────────────────────────────────────
    // Normally the bar's notch, which the bar draws: the body starts at its
    // bottom edge and this window leaves the notch's own area empty. With the
    // bar gone that area is a hole with the wallpaper or the film in it, so the
    // body starts higher: at the screen's edge under a fullscreen window (the
    // side strips are gone too), and at the thin strip in focus mode.
    readonly property bool barGone: !root.anchorWindow.visible
    readonly property bool noNotch: root.barGone || ShellState.focusMode
    readonly property real strip:   root.barGone ? 0 : theme.borderWidth
    readonly property real seam:    root.noNotch ? root.strip : theme.notchHeight

    // The bar's clock waits for this window to exist (see TopBar.rightHostReady).
    Component.onCompleted: {
        root.targetD = root.paneDepth
        root._meet()
    }
    // …and so does the next bar's, when the style of bar is changed (BarHost).
    onAnchorWindowChanged: root._meet()
    function _meet() {
        root.anchorWindow.rightSurface = body
        root.anchorWindow.rightHostReady = true
    }

    // The toast asks for the surface through the bar, per screen.
    Binding {
        target:   root.anchorWindow
        property: "rightToastShowing"
        value:    toast.showing
    }

    // LazyPopup calls this right after the build: the notification that caused
    // it was announced before the toast pane existed.
    function applyOpenState() { toast.applyOpenState() }

    // Audio's page and tab pill go back to their start once the panel is gone,
    // not on a timer's guess at when that is.
    Connections {
        target: root.life
        function onClosed() { audio.reset() }
    }

    // y = 0 is the screen top: the band is drawn over the bar's strip, and
    // the seam (the notch's bottom edge) is at y = root.seam.
    anchors.top:    true
    anchors.right:  !root.life.parked
    anchors.left:   !root.life.parked
    anchors.bottom: !root.life.parked
    implicitWidth:  1
    implicitHeight: 1

    exclusionMode: ExclusionMode.Ignore
    color:         "transparent"

    WlrLayershell.layer:         WlrLayer.Overlay
    // A pane the user opened holds the keyboard, never a toast (it arrives
    // unasked). It was the network pane only, and OnDemand — which a
    // compositor may grant only on a click — so the audio pane and the centre
    // took no key at all, not even Escape (UI/UX Phase 21).
    //
    // And while it does, it must also catch the click outside itself. Hyprland
    // pins the POINTER to a layer surface holding exclusive keyboard focus, so
    // the dismiss layer underneath (PopupDismiss) never saw that click: the
    // Wi-Fi and notification panes could not be closed at all (Andre,
    // 2026-09-27: "when i open anything from right notch … i cant close it").
    // One condition drives both, so the grab and the catcher cannot disagree.
    readonly property bool grabbing: root.life.open && root.pane !== "" && root.pane !== "toast"
    // Closing while another surface opens, it keeps the keyboard until its
    // close ends: released at once, the compositor could hand the keys to a
    // window before the opener's grab lands, and that focus move closes the
    // opener (a parked window's grab lands with its next frame).
    WlrLayershell.keyboardFocus: (root.grabbing || root.life.closing && Popups.anyOpen) && !root.life.parked ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // Outside the body: a click there closes the pane. Lowest in the stack.
    MouseArea {
        id: outside
        anchors.fill: parent
        enabled: root.grabbing
        acceptedButtons: Qt.AllButtons
        onClicked: Popups.closeAll()
    }

    // Holds the keyboard when the pane opens, whichever pane: Escape closes.
    // A pane's own controls take the focus once the user Tabs into them or
    // clicks one, and their Escape still goes first (the network pane's
    // sub-pages). Starting here, rather than inside a pane, also keeps a focus
    // ring off the pane until the keyboard is actually used.
    Item {
        focus: root.grabbing
        Keys.onEscapePressed: Popups.closeAll()
        Keys.onPressed: function (event) { InputModality.key(event); event.accepted = false }
    }

    visible: root.life.windowVisible
    updatesEnabled: root.life.windowUpdates

    // ── Finished sizes per pane ─────────────────────────────────────────────
    // Sized to what the network tab has to show, between 320 and 648 (brief
    // §F.4: a fixed 648 px showed four networks and ~230 px of empty body). A
    // tab that does not say keeps the full depth.
    readonly property int networkDepth: {
        const pref = netLoader.item ? netLoader.item.preferredHeight : -1
        if (pref < 0) return theme.px(648)
        return Math.max(theme.px(320), Math.min(theme.px(648), Math.round(pref + theme.popupPadding * 2)))
    }
    readonly property int audioDepth:         theme.px(320)
    readonly property int notificationsDepth: Math.min(theme.px(700), notifications.bodyHeight)
    readonly property int paneDepth: root.pane === "network"       ? root.networkDepth
                                   : root.pane === "notifications" ? root.notificationsDepth
                                   : root.pane === "audio"         ? root.audioDepth
                                   : root.pane === "battery"       ? battery.bodyHeight
                                   : root.pane === "toast"         ? toast.bodyHeight
                                   : 0

    // D1. Retargets over a page beat while the body is up (a pane switch, a
    // notification arriving in the open centre); from closed it is simply the
    // pane's.
    // Driven, not a Behavior: the pause has to be decided from the depth the
    // body is leaving, and a Behavior starts before a binding beside it has
    // seen the new depth (measured: the pause ran at 0 ms).
    property real targetD: 0
    onPaneDepthChanged: root._retarget()
    function _retarget() {
        if (root.life.progress <= 0) { dAnim.stop(); root.targetD = root.paneDepth; return }
        // A card leaving the open centre: the cards below close up a beat
        // later (NotificationList's removeDisplaced), so the body waits the
        // same beat — shrinking at once, it clipped the card still rising.
        dWait.duration = root.pane === "notifications" && root.paneDepth < root.targetD
                         ? Motion.contentDelay : 0
        dMove.to = root.paneDepth
        dAnim.restart()
    }
    SequentialAnimation {
        id: dAnim
        PauseAnimation { id: dWait }
        MotionMove { id: dMove; target: root; property: "targetD"; role: "page"; curve: Motion.standard }
    }


    // ── Body ────────────────────────────────────────────────────────────────
    // Under Reduce Motion a close holds the finished shape and fades it. The
    // band above the seam is dropped instead of faded: fading it showed the
    // bar's solid notch inside a translucent band for the length of the fade.
    // So while such a close runs, everything above the seam is clipped away
    // and the notch is the bar's own again from the first frame; only the
    // body below fades.
    Item {
        id: bodyClip
        readonly property bool bandGone: !root.life.open && root.life.exitDuration <= 0
        y: bodyClip.bandGone ? root.seam : 0
        width: root.width
        height: root.height - bodyClip.y
        clip: bodyClip.bandGone

        FluidShape {
            id: body
            y: -bodyClip.y
            width: root.width
            height: root.height
            family:   "rightPour"
            // Depth is the lead channel, width the body (TopBar.rightLife).
            motion:   root.life.frame
            depthLeads: true
            color:    Theme.background
            opacity:  root.life.alpha
            geometry: ({
                winW:        root.width,
                strip:       root.strip,
                seam:        root.seam,
                shoulder:    theme.notchShoulder,
                notchBottom: root.noNotch ? 0 : theme.notchBottom,
                notchW:      root.anchorWindow.rNaturalWidth,
                w:           root.anchorWindow.rightTargetW,
                h:           root.targetD,
                r:           theme.radiusL
            })
        }
    }

    mask: Region { item: root.grabbing ? outside : root.life.open ? hit : null }
    Item {
        id: hit
        x: body.result.bounds.x; y: body.result.bounds.y
        width: body.result.bounds.w; height: body.result.bounds.h
        // The body keeps its own clicks from the catcher beneath it.
        MouseArea {
            anchors.fill: parent
            enabled: root.grabbing
            acceptedButtons: Qt.AllButtons
        }
        // The band over the notch: clicking the notch again closes the pane,
        // as it would have had the bar been on top.
        MouseArea {
            width: parent.width
            height: Math.max(0, root.seam - parent.y)
            enabled: root.grabbing
            onClicked: Popups.closeAll()
        }
    }

    // ── Content, at its finished layout, revealed by the body's clip ────────
    component PaneSlot: Item {
        id: slot
        property string key
        readonly property bool current: root.pane === slot.key
        visible: slot.opacity > 0
        opacity: 0

        // Cross-fade on a switch while the panel is up; from closed, the pane
        // is simply the one on screen and the surface's content channel
        // carries it in.
        // The incoming pane waits for the outgoing one's fade, so the two are
        // never both at half strength over each other: out 70, then in 130 —
        // the page beat the body's own retarget runs on.
        onCurrentChanged: {
            fade.stop()
            if (root.life.progress <= 0) { slot.opacity = slot.current ? 1 : 0; return }
            fadeWait.duration = slot.current ? Motion.fadeOut : 0
            fadeMove.to = slot.current ? 1 : 0
            fadeMove.duration = slot.current ? Motion.fadeIn : Motion.fadeOut
            fade.start()
        }
        Component.onCompleted: slot.opacity = slot.current ? 1 : 0
        SequentialAnimation {
            id: fade
            PauseAnimation { id: fadeWait }
            NumberAnimation {
                id: fadeMove
                target: slot; property: "opacity"
                easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.effects
            }
        }
    }

    Item {
        id: reveal
        x: body.result.clip.x; y: body.result.clip.y
        width: body.result.clip.w; height: body.result.clip.h
        clip: true
        // Keys travel up from whatever has focus, so Escape lives on an
        // ancestor of every pane too: the catcher above loses focus the moment
        // anything inside a pane takes it (measured on ArchMenu). A pane that
        // handles Escape itself (the network pane's sub-pages) still does first.
        Keys.onEscapePressed: Popups.closeAll()
        Keys.onPressed: function (event) { InputModality.key(event); event.accepted = false }

        Item {
            id: content
            // Window coordinates, whatever the clip is doing.
            x: -reveal.x; y: -reveal.y
            width: root.width; height: root.height

            opacity: root.life.content
            transform: Translate { y: (1 - root.life.content) * Motion.travel(theme.px(10)) }

            PaneSlot {
                key: "network"
                readonly property int bodyW: theme.networkPopupWidth + theme.notchRadius
                x: root.width - bodyW + theme.popupPadding
                y: root.seam + theme.popupPadding
                width:  bodyW - theme.popupPadding * 2
                height: root.networkDepth - theme.popupPadding * 2

                // Built on the first visit and kept, like the window it was.
                Loader {
                    id: netLoader
                    anchors.fill: parent
                    active: parent.current || item !== null
                    sourceComponent: Component { NetworkPane { theme: root.theme; focus: true; settled: root.life.phase === "Open" } }
                }
            }

            PaneSlot {
                key: "notifications"
                readonly property int bodyW: theme.notificationsWidth + theme.notchRadius
                x: root.width - bodyW + theme.popupPadding
                y: root.seam + theme.popupPadding
                width:  bodyW - theme.popupPadding * 2
                height: root.notificationsDepth - theme.popupPadding

                NotificationsPane {
                    id: notifications
                    theme: root.theme
                    width: parent.width
                }
            }

            PaneSlot {
                key: "audio"
                // Audio's own width, not the pane on screen's: switching away,
                // the fading audio content must not jump to the next pane's.
                readonly property int bodyW: theme.px(Popups.audioPage === "mixer" ? 300 : 200) + theme.notchRadius
                x: root.width - bodyW + theme.px(10)
                y: root.seam + theme.px(12)
                width:  bodyW - theme.px(10) - theme.borderWidth - theme.px(6)
                height: root.audioDepth - theme.px(24)

                AudioControl {
                    id: audio
                    anchors.fill: parent
                }
            }

            PaneSlot {
                key: "battery"
                readonly property int bodyW: theme.batteryPopupWidth + theme.notchRadius
                x: root.width - bodyW + theme.popupPadding
                y: root.seam + theme.popupPadding
                width:  bodyW - theme.popupPadding * 2
                height: battery.implicitHeight

                BatteryPane {
                    id: battery
                    theme: root.theme
                    width: parent.width
                    onScreen: root.pane === "battery" && root.life.mapped
                    screenName: root.screen ? root.screen.name : ""
                }
            }

            PaneSlot {
                key: "toast"
                x: root.width - toast.width
                y: root.seam
                width:  toast.width
                height: toast.bodyHeight

                NotificationToast {
                    id: toast
                    off: SettingsService.newBar
                    theme: root.theme
                    blocked:     Popups.networkOpen || Popups.notificationsOpen
                    surfaceIdle: !root.life.mapped || root.pane !== "toast"
                }
            }
        }
    }
}
