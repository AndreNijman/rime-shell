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
    readonly property bool typing: MobileState.view !== "app" || MobileState.sheet !== ""
                                   || (MobileState.shade > 0 && !MobileState.shadeLeaving)
    WlrLayershell.keyboardFocus: root.typing ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // With an app in front and only the last of a move still running, a touch is
    // already the app's.
    readonly property bool passing: MobileState.view === "app" && !MobileState.gesturing && MobileState.shade === 0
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

        // The wallpaper is behind all of it, except while the shade or a sheet
        // is over an app.
        Item {
            anchors.fill: parent
            visible: MobileState.view !== "app" || MobileState.cards || MobileState.launching !== null && MobileState.cover === 1
            Rectangle { anchors.fill: parent; color: Theme.background }
            Image {
                anchors.fill: parent
                source: WallpaperService.currentWall !== "" ? "file://" + WallpaperService.currentWall : ""
                sourceSize: Qt.size(Phone.width, Phone.height)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
            Rectangle { anchors.fill: parent; color: Theme.background; opacity: 0.35 + 0.35 * (1 - MobileState.home) }
            // Darker (or lighter, by the palette) under the icons' names.
            Rectangle {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: parent.height * 0.6
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.alpha(Theme.background, 0) }
                    GradientStop { position: 0.6; color: Qt.alpha(Theme.background, 0.75) }
                }
            }
        }

        HomeView {
            anchors.fill: parent
            opacity: MobileState.home * (1 - MobileState.drawer)
            // There from the moment it is chosen: the first frame has it at 0, and
            // a quick thumb is on an icon by then.
            visible: opacity > 0 || enabled && MobileState.drawer === 0
            enabled: MobileState.view === "home"
            scale: 0.94 + 0.06 * MobileState.home
        }
        SwitcherView {
            anchors.fill: parent
            visible: MobileState.cards && opacity > 0
            opacity: 1 - MobileState.home
        }
        StatusRow {
            width: parent.width
            visible: MobileState.view !== "app" || MobileState.cards
            showClock: MobileState.home < 1 || MobileState.drawer > 0
        }
        ShadePull { width: parent.width; height: Phone.statusHeight; enabled: MobileState.view !== "app" }

        AppDrawer {
            width: parent.width
            height: parent.height - Phone.statusHeight
            y: Phone.statusHeight + (1 - MobileState.drawer) * height
            visible: MobileState.drawer > 0
            enabled: !MobileState.drawerLeaving
        }

        // The app opening: its icon's card grows to the screen and waits there.
        Rectangle {
            id: splash
            readonly property rect from: MobileState.launching ? MobileState.launching.from : Qt.rect(0, 0, 0, 0)
            readonly property real g: MobileState.grow
            visible: MobileState.launching !== null
            opacity: MobileState.cover
            x: from.x * (1 - g); y: from.y * (1 - g)
            width: from.width + (Phone.width - from.width) * g
            height: from.height + (Phone.height - from.height) * g
            radius: root.theme.px(28) * (1 - g * g)
            color: Theme.surfaceBase
            AppIcon {
                anchors.centerIn: parent
                width: root.theme.px(56) + root.theme.px(40) * splash.g; height: width
                entry: MobileState.launching ? MobileState.launching.entry : null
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

        ShadeView { anchors.fill: parent; enabled: !MobileState.shadeLeaving }

        BottomSheet { anchors.fill: parent; enabled: MobileState.sheet !== "" }

        // One line about something that did not work.
        Rectangle {
            visible: MobileState.notice !== ""
            anchors { bottom: parent.bottom; bottomMargin: Phone.navHeight + root.theme.px(96); horizontalCenter: parent.horizontalCenter }
            width: Math.min(parent.width - 2 * Phone.edge, line.implicitWidth + root.theme.px(40)); height: root.theme.px(48)
            radius: height / 2; color: Theme.surfaceHigh
            Text {
                id: line
                anchors.centerIn: parent
                width: Math.min(implicitWidth, Phone.width - 2 * Phone.edge - root.theme.px(40)); elide: Text.ElideRight
                text: MobileState.notice; color: Theme.textPrimary
                font.family: Theme.fontUi; font.pixelSize: root.theme.fs(14)
            }
        }

        // Back, from either side, for whatever of the shell's is open.
        Repeater {
            model: [true, false]
            BackStrip {
                required property bool modelData
                atLeft: modelData
                visible: MobileState.canGoBack && (modelData ? SettingsService.backLeft : SettingsService.backRight)
                y: Phone.statusHeight
                x: atLeft ? 0 : root.width - width
                height: root.height - y - Phone.navHeight - (OskService.open ? OskService.height : 0)
            }
        }

        GestureStrip { id: strip; anchors { left: parent.left; right: parent.right; bottom: parent.bottom } }
    }

    // Back, for a keyboard: Escape closes what is on top.
    Item {
        focus: true
        Keys.onEscapePressed: if (MobileState.canGoBack) MobileState.back()
    }
    Component.onCompleted: MobileState.ready = true
}
