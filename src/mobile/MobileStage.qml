import QtQuick
import Quickshell
import Quickshell.Wayland
import "../"
import "../services"

// ─────────────────────────────────────────────────────────────────────────────
// MobileStage — everything the shell draws over the whole screen: home, the
// cards, the app opening, the drawer, the shade and the sheets.
//
// One window, so a finger's move is one frame. It is unmapped whenever an app
// is simply in front (MobileState.stageUp), so it costs an app nothing.
//
// It maps transparent over the app, and draws once it has the app's picture to
// put in its place (AppShot).
// ─────────────────────────────────────────────────────────────────────────────
PanelWindow {
    id: root

    readonly property ThemeSet theme: Phone.theme
    screen: Phone.screen
    visible: (MobileState.stageUp || root.lingers) && Phone.settled
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.namespace: "rime-mobile-stage"
    WlrLayershell.layer: WlrLayer.Overlay
    // An app keeps its keyboard until it has been left. Not `shadeOpen`: that
    // turns false as a finger starts to push the shade back up, and a window
    // that loses the keyboard loses the finger too (Qt cancels the grab).
    // For the same reason an app that opens gets it once it is quite clear, and
    // not before a finger that came down meanwhile is lifted.
    readonly property bool typing: MobileState.view !== "app" || MobileState.sheet !== "" || MobileState.launching !== null
                                   || (MobileState.shade > 0 && !MobileState.shadeLeaving) || root.fingered
    property bool fingered: false
    Connections {
        target: MobileState
        function onTouchingChanged() { root.fingered = MobileState.touching && root.typing }
    }
    // labwc overlooks a window that asked for the keyboard while the screen was
    // locked, also once it no longer is: it is asked when the lock has gone.
    WlrLayershell.keyboardFocus: root.typing && !LockState.locked && !LockState.lockSecure ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // With an app in front and only the last of a move still running, a touch is
    // already the app's. Not from the touch of the pill on: what takes touches
    // changes only with a frame, and a quick thumb is on an icon before that.
    readonly property bool passing: MobileState.view === "app" && !MobileState.gesturing && !MobileState.touching && MobileState.shade === 0
                                    && MobileState.sheet === "" && MobileState.launching === null
    mask: !MobileState.stageUp ? nothing : root.passing ? stripOnly : null
    Region { id: stripOnly; item: strip }
    // The last of it takes no touches and shows nothing, and is there a moment
    // longer: a finger the compositor had already given to this window, as it
    // was about to go, would otherwise be nobody's.
    Region { id: nothing }
    // Set while it is still up: set as it goes, it would go and come back.
    property bool lingers: MobileState.stageUp
    Timer { id: last; interval: 200; onTriggered: root.lingers = false }
    Connections {
        target: MobileState
        function onStageUpChanged() { if (MobileState.stageUp) { last.stop(); root.lingers = true } else last.restart() }
    }

    // Under everything, while the picture of the app being left is taken.
    AppShot { id: shot; anchors.fill: parent }

    Item {
        id: stage
        anchors.fill: parent
        // Not `visible`: a tap on home before the picture is in still counts.
        opacity: shot.taking || !MobileState.stageUp ? 0 : 1

        // Under all of Controls nothing is drawn. Not `visible`: a finger that
        // came down here still has it.
        Item {
            anchors.fill: parent
            opacity: MobileState.shade > 0.998 ? 0 : 1

            // The wallpaper is behind all of it, except while the shade or a sheet
            // is over an app.
            Backdrop {
                anchors.fill: parent
                visible: MobileState.view !== "app" || MobileState.cards || MobileState.closing !== null
            }

            // It makes way upwards for the app list.
            HomeView {
                id: homeView
                width: parent.width; height: parent.height
                opacity: MobileState.homeShown * Math.max(0, 1 - 3 * MobileState.drawer)
                y: -90 * root.theme.scale * MobileState.drawer
                arriving: MobileState.arriving
                // There from the moment it is chosen: the first frame has it at 0, and
                // a quick thumb is on an icon by then.
                visible: opacity > 0 || enabled && MobileState.drawer === 0
                enabled: MobileState.view === "home"
                scale: MobileState.homeSize
            }
            // The PIN pad on its way out: the lock and its own are gone with the PIN.
            Loader {
                active: LockState.locked || MobileState.arriving > 0
                opacity: Math.max(0, 2 * MobileState.arriving - 1); visible: opacity > 0 && MobileState.padLeft
                y: root.theme.scale * (372 - 110 * (1 - MobileState.arriving)); anchors.horizontalCenter: parent.horizontalCenter
                enabled: false
                sourceComponent: PinPad {}
            }
            SwitcherView {
                anchors.fill: parent
                visible: MobileState.cards
            }
            // The app list: a solid sheet that comes up over the picture and home. It
            // leaves with home, when an app opens out of it.
            Item {
                anchors.fill: parent
                scale: MobileState.homeSize
                opacity: MobileState.homeShown * (MobileState.drawer > 0 ? 1 : homeView.restOpacity)
                visible: opacity > 0
                Item {
                    id: sheet
                    width: parent.width; height: stage.height
                    y: stage.height * (1 - MobileState.drawer)
                    visible: MobileState.drawer > 0
                    enabled: !MobileState.drawerLeaving
                    Rectangle { anchors.fill: parent; color: PhoneLook.page
                                topLeftRadius: root.theme.px(PhoneLook.corner.screen); topRightRadius: topLeftRadius }
                    // Taps between the icons are not for the home screen underneath.
                    MouseArea { anchors.fill: parent }
                    AppDrawer { anchors.fill: parent; search: searchField }
                }
                SearchField { id: searchField; pressed: homeView.searchPressed; low: homeView.dockLow * (1 - MobileState.drawer) }
            }
            ShadePull { width: parent.width; height: Phone.statusHeight; enabled: MobileState.view !== "app" }

            // The app opening: its icon's card grows to the screen and waits there.
            AppCard {
                id: splash
                readonly property var of: MobileState.launching ?? MobileState.closing
                visible: splash.of !== null
                enabled: MobileState.launching !== null     // on its way back, touches are for what is under it
                opacity: MobileState.closing !== null && !(MobileState.landing?.on ?? false) ? Math.min(1, 4 * MobileState.full) : MobileState.cover
                wide: MobileState.cardW; full: MobileState.full; flat: false
                x: MobileState.cardX - width / 2; y: MobileState.cardY - height / 2
                docked: MobileState.landing?.docked ?? false
                entry: splash.of ? splash.of.entry : null
                MouseArea { anchors.fill: parent; z: 3 }
                TouchButton {
                    anchors { bottom: parent.bottom; bottomMargin: Phone.navHeight + root.theme.px(28); horizontalCenter: parent.horizontalCenter }
                    visible: splash.slow; z: 4
                    label: "Cancel"; fill: PhoneLook.surface; ink: PhoneLook.ink
                    onTapped: MobileState.cancelLaunch()
                }
                property bool slow: false
                onVisibleChanged: slow = false
                Timer { interval: 4000; running: splash.visible; onTriggered: splash.slow = true }
            }
            // Over the card too: an app that takes its time has the clock over it from the start.
            StatusRow {
                width: parent.width
                visible: MobileState.view !== "app" || MobileState.cards
                // Over an app, or one that nearly is, it is in the app's ink; it changes once.
                readonly property bool apped: (MobileState.cards && MobileState.choice < 0.5 || MobileState.launching !== null || MobileState.closing !== null)
                showClock: apped && MobileState.full > 0.6 || MobileState.choice > 0.5 || MobileState.drawer > 0.95
                ink: apped && MobileState.full > 0.9 ? MobileState.cards ? Strips.topInk : PhoneLook.pageInk
                     : MobileState.drawer > 0.95 ? PhoneLook.pageInk : PhoneLook.overPicture
            }
        }

        ShadeView { anchors.fill: parent; enabled: !MobileState.shadeLeaving }

        BottomSheet { anchors.fill: parent; enabled: MobileState.sheet !== "" }

        // Back, from either side, for whatever of the shell's is open.
        Repeater {
            model: [true, false]
            BackStrip {
                required property bool modelData
                atLeft: modelData
                visible: MobileState.canGoBack && (modelData ? Phone.backLeft : Phone.backRight)
                y: Phone.statusHeight
                x: atLeft ? 0 : root.width - width
                height: root.height - y - Phone.navHeight - (OskService.open ? OskService.height : 0)
            }
        }

        // Over an app the pill is the strip's own (MobileNavBar), until something of the shell's is behind it.
        GestureStrip { id: strip
                       ink: MobileState.shade > 0.5 || MobileState.sheet !== "" || MobileState.drawer > 0.05 || MobileState.launching !== null
                            ? PhoneLook.ink : PhoneLook.overPicture
                       opacity: MobileState.view !== "app" || MobileState.cards || MobileState.launching !== null || MobileState.sheet !== ""
                                || MobileState.shade > (MobileState.shadeLow ? 0 : 0.95) ? 1 : 0
                       anchors { left: parent.left; right: parent.right; bottom: parent.bottom } }
    }

    // Back, for a keyboard: Escape closes what is on top.
    Item {
        focus: true
        Keys.onEscapePressed: if (MobileState.canGoBack) MobileState.back()
    }
    Component.onCompleted: MobileState.ready = true
}
