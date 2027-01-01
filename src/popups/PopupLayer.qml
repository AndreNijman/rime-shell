import QtQuick
import Quickshell
import "../"
import "../components"
import "../services"

// ============================================================
// PopupLayer — the only file that instantiates popup windows.
//
// shell.qml creates the anchor windows and passes them in.
// To add a new popup:
//   1. Create the .qml file in src/popups/
//   2. Add its anchor window as a property here (if new)
//   3. Instantiate it below under the right section, wrapped in a
//      LazyPopup whose `wanted` is that popup's own open flag
//
// Every popup here is built on first open rather than at login. See
// components/LazyPopup.qml for why the instance is then kept rather than
// unloaded on close.
// ============================================================

Scope {
    id: root

    // ── Anchor windows (set by shell.qml) ───────────────────
    required property var topBar       // TopBar PanelWindow
    required property var leftBorder   // left Border PanelWindow
    required property var rightBorder  // right Border PanelWindow
    required property var bottomBorder // bottom Border PanelWindow

    // What has been built, for a test to look at.
    readonly property var quickControl: quickLoader.item

    // ── Border-anchored popups ───────────────────────────────

    // Left border → center
    LazyPopup {
        wanted: Popups.archMenuOpen
        elsewhere: Popups.barPanels.menu !== undefined
        ArchMenu {
            anchorWindow: root.leftBorder
        }
    }

    // Bottom border → slides up
    LazyPopup {
        wanted: Popups.wallpaperOpen
        elsewhere: Popups.barPanels.wallpaper !== undefined
        WallpaperPopup {}
    }

    // Bottom-right corner → clipboard history + emoji
    LazyPopup {
        wanted: Popups.clipboardOpen
        elsewhere: Popups.barPanels.clipboard !== undefined
        ClipboardPopup {}
    }

    // ── TopBar-anchored popups ───────────────────────────────

    // Right strip — volume and brightness.
    LazyPopup {
        id: quickLoader
        wanted: Popups.quickOpen
        elsewhere: Popups.barPanels.quick !== undefined
        QuickControl {
            anchorWindow: root.topBar
        }
    }

    // Center notch — dashboard (expands below the center notch)
    LazyPopup {
        wanted: Popups.dashboardOpen
        elsewhere: Popups.barPanels.dashboard !== undefined
        Dashboard {
            anchorWindow: root.topBar
        }
    }

    // Right notch — the network panel, the notification centre, audio and the
    // toast, as panes of one surface that pours out of the notch (RightPanel.qml).
    //
    // The toast's trigger is NOT Popups.notificationToastOpen: that flag is
    // written ONLY by the toast itself, so gating construction on it alone was
    // a deadlock — no window, so no listener, so nothing ever set the flag, so
    // toasts never appeared at all. The service's own record of the last
    // announced notification is the real trigger.
    LazyPopup {
        wanted: Popups.networkOpen && !Popups.barPanels[Popups.networkPage || "wifi"]
                || Popups.notificationsOpen && !Popups.barPanels.notifications
                || Popups.audioOpen && !Popups.barPanels.sound || Popups.batteryOpen && !Popups.barPanels.battery
                || !SettingsService.newBar && (Popups.notificationToastOpen || NotificationService.lastToast !== null)
        RightPanel {
            anchorWindow: root.topBar
        }
    }

    // Screen recorder strip options — appears below center notch on hover.
    // Driven by ScreenRecService rather than a Popups flag.
    LazyPopup {
        wanted: ScreenRecService.openStrip !== ""
        ScreenRecOptionsPopup {
            anchorWindow: root.topBar
        }
    }

    // Workspace overview (SUPER+Tab) — grows out of the centre notch, as the
    // Dashboard does, on the output it was asked for (Popups.overviewScreen).
    LazyPopup {
        wanted: Popups.overviewOpen
        elsewhere: Popups.barPanels.overview !== undefined
        Overview {
            anchorWindow: root.topBar
        }
    }

    // Desktop right-click menu. Full-screen overlay rather than an anchored
    // popup: it places itself at the pointer, so it has no anchor window.
    LazyPopup {
        wanted: Popups.contextMenuOpen
        elsewhere: Popups.barPanels.desktop !== undefined
        ContextMenu {}
    }
}
