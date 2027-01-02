import QtQuick
import Quickshell
import "../"
import "../components"
import "../modules/Left"
import "../modules/Left/layouts.js" as Layouts
import "../services/terminals.js" as Terms
import "../services/compositor/title.js" as Title
import "state"
import "icons.js" as Icons

// The left side: the Rime mark, the workspaces, the window layout, and the
// name of the app you are in (on labwc, the apps themselves).
Row {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    required property string screenName
    required property color  ink
    required property bool   onLight
    required property real   room       // up to where the plates begin

    readonly property bool seen: !ShellState.fullscreenCovers(root.screenName)
    spacing: 0
    function _panel(key) {
        const up = Popups.barPanel === key
        Popups.closeAll()
        if (up) return
        BarState.asked = root.screenName
        Popups.barPanel = key
    }

    BarButton {
        id: mark
        objectName: "barMark"
        ink: root.ink
        label: "Power menu"
        tip: KeybindService.hint("Power menu", "PowerMenu-toggle")
        open: Popups.archMenuOpen
        onActivated: { const next = !Popups.archMenuOpen; Popups.closeAll(); BarState.asked = root.screenName; Popups.archMenuOpen = next }
        RimeMark {
            width: root.theme.px(20); height: Math.round(width * 36.194 / 44)
            small: true
            accent: root.ink; foreground: root.ink
        }
    }

    BarWorkspaces {
        id: spaces
        ink: root.ink; onLight: root.onLight
    }

    // Hyprland's scratchpad, while it is up.
    BarButton {
        visible: CompositorService.can.specialWorkspace && CompositorService.specialWorkspaceOpen
        ink: root.ink; open: true
        label: "Close the scratchpad"
        onActivated: CompositorService.toggleSpecialWorkspace("magic")
        BarIcon { name: "scratch"; color: root.ink; size: root.theme.px(17) }
    }

    BarButton {
        id: tiling
        objectName: "barLayout"
        visible: CompositorService.can.tilingLayout
        ink: root.ink
        open: Popups.barPanel === "layout"
        readonly property string name: Layouts.name(CompositorService.layoutName)
        label: "Window layout: " + tiling.name + ". Choose a layout"
        tip: tiling.name === "" ? "Window layout"
           : CompositorService.layoutName === "monocle" && CompositorService.layoutWindowCount > 1
             ? "Window layout: " + tiling.name + " (" + CompositorService.layoutWindowCount + " windows, Alt+Tab switches)"
             : "Window layout: " + tiling.name
        onActivated: root._panel("layout")
        BarIcon { art: Icons.layout(CompositorService.layoutName); color: root.ink; size: root.theme.px(16) }
        ServiceRef { service: CompositorService.layoutRef; active: tiling.visible && root.seen }
    }

    readonly property real _left: root.room - mark.width - spaces.width - (tiling.visible ? tiling.width : 0) - root.theme.px(24)

    AppDock {
        id: dock
        anchors.verticalCenter: parent.verticalCenter
        screenName: root.screenName
        ink: root.ink
        itemWidth: root.theme.px(32); itemHeight: root.theme.px(BarState.style.bar)
        availableWidth: Math.max(0, root._left - (rest.visible ? rest.width : 0))
    }
    // The apps the dock has no room for: every window, in a list.
    BarButton {
        id: rest
        objectName: "barRest"
        visible: dock.applications.length > 5 || dock.visible && dock.applications.length * root.theme.px(34) > root._left
        ink: root.ink
        open: Popups.barPanel === "windows"
        label: "All open windows"
        onActivated: root._panel("windows")
        BarIcon { name: "chevron"; color: root.ink; size: root.theme.px(16) }
    }

    ServiceRef { service: CompositorService.titleRef; active: app.visible && root.seen }
    BarButton {
        id: app
        objectName: "barApp"
        visible: !dock.visible && root._left > root.theme.px(60)
        ink: root.ink
        pad: root.theme.px(10)
        open: Popups.barPanel === "windows"
        label: name.text + ". Show the open windows"
        tip: "Open windows"
        onActivated: root._panel("windows")
        BarText {
            id: name
            objectName: "barAppName"
            k: root.theme.scale
            width: Math.min(implicitWidth, root._left - 2 * app.pad)
            color: root.ink
            font.weight: Font.DemiBold
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: {
                const id = CompositorService.focusedAppName
                DesktopEntries.applications.values   // look again when the app list changes
                const e = id && id !== "Desktop" ? DesktopEntries.heuristicLookup(id) : null
                return Title.appLabel(id, e ? e.name : "", Terms.keyForAppId(id) !== "" ? Terms.displayName(id) : "")
            }
        }
    }
}
