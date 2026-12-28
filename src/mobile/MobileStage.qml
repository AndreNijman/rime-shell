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
    visible: MobileState.stageUp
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
    mask: root.passing ? stripOnly : null
    Region { id: stripOnly; item: strip }

    // Under everything, while the picture of the app being left is taken.
    AppShot { id: shot; anchors.fill: parent }

    Item {
        id: stage
        anchors.fill: parent
        // Not `visible`: a tap on home before the picture is in still counts.
        opacity: shot.taking ? 0 : 1

        // Under all of Controls nothing is drawn. Not `visible`: a finger that
        // came down here still has it.
        Item {
            anchors.fill: parent
            opacity: MobileState.shade > 0.998 ? 0 : 1

            // The wallpaper is behind all of it, except while the shade or a sheet
            // is over an app.
            Backdrop {
                anchors.fill: parent
                visible: MobileState.view !== "app" || MobileState.cards || MobileState.launching !== null && MobileState.cover === 1
                soft: true
                flat: Math.max(1 - MobileState.home, MobileState.arriving, MobileState.drawer)
            }

            // Gone by a third of the way up, before the apps come in: two sets of
            // icons are never seen through each other.
            HomeView {
                id: homeView
                anchors.fill: parent
                transform: Translate { y: -90 * root.theme.scale * MobileState.drawer }
                opacity: MobileState.home * Math.max(0, 1 - 3 * MobileState.drawer)
                arriving: MobileState.arriving
                // There from the moment it is chosen: the first frame has it at 0, and
                // a quick thumb is on an icon by then.
                visible: opacity > 0 || enabled && MobileState.drawer === 0
                enabled: MobileState.view === "home"
                scale: MobileState.homeSize
            }
            SwitcherView {
                anchors.fill: parent
                visible: MobileState.cards && MobileState.home < 1
            }
            StatusRow {
                width: parent.width
                visible: MobileState.view !== "app" || MobileState.cards
                showClock: MobileState.home < 1 || MobileState.drawer > 0
                ink: PhoneLook.ink
            }
            ShadePull { width: parent.width; height: Phone.statusHeight; enabled: MobileState.view !== "app" }

            // Taps between the icons are not for the home screen underneath.
            MouseArea { anchors { fill: parent; topMargin: Phone.statusHeight } enabled: MobileState.drawer > 0 && !MobileState.drawerLeaving }
            // On its way it ends behind the search field, and never shows below it.
            Item {
                width: parent.width; height: parent.height - searchField.anchors.bottomMargin - searchField.height / 2
                clip: true
                AppDrawer {
                    width: parent.width; height: stage.height
                    search: searchField
                    transform: Translate { y: 260 * root.theme.scale * (1 - MobileState.drawer) }
                    opacity: Math.max(0, Math.min(1, 1.8 * (MobileState.drawer - 0.3)))
                    visible: MobileState.drawer > 0
                    enabled: !MobileState.drawerLeaving
                }
            }
            // Home's and the apps': it stays where it is as one becomes the other.
            Item {
                anchors.fill: parent
                scale: MobileState.homeSize
                opacity: MobileState.home * (MobileState.drawer > 0 ? 1 : homeView.restOpacity)
                visible: opacity > 0
                SearchField { id: searchField; pressed: homeView.searchPressed }
            }

            // The app opening: its icon's card grows to the screen and waits there.
            Rectangle {
                id: splash
                readonly property var of: MobileState.launching ?? MobileState.closing
                readonly property rect from: splash.of ? splash.of.from : Qt.rect(0, 0, 0, 0)
                readonly property real g: MobileState.grow
                visible: splash.of !== null
                enabled: MobileState.launching !== null     // on its way back, touches are for what is under it
                opacity: splash.of?.fades ? Math.min(1, 1.5 * splash.g) : MobileState.cover
                x: from.x * (1 - g); y: from.y * (1 - g)
                width: from.width + (Phone.width - from.width) * g
                height: from.height + (Phone.height - from.height) * g
                radius: root.theme.px(28) * (1 - g * g)
                color: Theme.surfaceBase
                AppIcon {
                    anchors.centerIn: parent
                    // Its largest size once, and scaled: a new size is a new picture to read.
                    width: root.theme.px(96); height: width; scale: (56 + 40 * splash.g) / 96
                    entry: splash.of ? splash.of.entry : null
                }
                MouseArea { anchors.fill: parent }
                TouchButton {
                    anchors { bottom: parent.bottom; bottomMargin: Phone.navHeight + root.theme.px(28); horizontalCenter: parent.horizontalCenter }
                    visible: splash.slow
                    label: "Cancel"; fill: Theme.surfaceRaised
                    onTapped: MobileState.cancelLaunch()
                }
                property bool slow: false
                onVisibleChanged: slow = false
                Timer { interval: 4000; running: splash.visible; onTriggered: splash.slow = true }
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
        GestureStrip { id: strip; ink: PhoneLook.ink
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
