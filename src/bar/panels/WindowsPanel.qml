import QtQuick
import Quickshell
import "../"
import "../state"
import "../../"
import "../../components"
import "../../services"
import "../../services/terminals.js" as Terms
import "../../services/compositor/title.js" as Title

// The open windows of every workspace: go to one, or close it.
BarPanel {
    id: root
    panelWidth: root.theme.px(320)
    ServiceRef { service: CompositorService.windowsRef; active: root.shown }

    // Hyprland's list empties when nobody asks for it; that is no window closing.
    readonly property var live: root.shown ? CompositorService.windows : []
    onLiveChanged: if (root.shown) kept.source = root.live
    onClosed: kept.source = []
    onOpened: { kept.source = CompositorService.windows; kept.clear() }
    Kept { id: kept; same: (a, b) => a.handle === b.handle }

    function appName(w) {
        const e = w.appId ? DesktopEntries.heuristicLookup(w.appId) : null
        return Title.appLabel(w.appId || w.title, e ? e.name : "", Terms.keyForAppId(w.appId) !== "" ? Terms.displayName(w.appId) : "")
    }
    function place(w) {
        const ws = CompositorService.workspaces.find(s => s.id === w.workspaceId)
        return ws ? "Workspace " + (ws.idx !== undefined ? ws.idx : ws.name) : w.workspaceId < -1 ? "Scratchpad" : ""
    }

    PanelHead { width: root.contentWidth; text: "Open windows" }
    PanelList {
        width: root.contentWidth
        visible: kept.ids.length > 0
        spacing: 0
        most: root.maxHeight - root.pad.top - root.pad.bottom - root.theme.px(90)
        // A column of its own: the rows fold by themselves, the list need not slide them.
        Column {
            width: parent.width
            Repeater {
                model: ScriptModel { values: kept.ids }
                PanelFold {
                    id: fold
                    required property var modelData
                    readonly property var kin: kept.row(modelData)
                    readonly property var w: fold.kin.thing || ({ title: "", appId: "", workspaceId: -1, focused: false, handle: null })
                    width: root.contentWidth; gap: root.theme.px(4)
                    gone: fold.kin.gone
                    onFolded: kept.drop(modelData)
                    PanelRow {
                        id: row
                        readonly property string at: root.place(fold.w)
                        width: fold.width
                        icon: "one"; bare: true
                        picture: { DesktopEntries.applications.values; return IconService.forEntry(fold.w.appId ? DesktopEntries.heuristicLookup(fold.w.appId) : null) }
                        label: root.appName(fold.w)
                        sub: [row.at, fold.w.title !== row.label ? fold.w.title : ""].filter(s => s !== "").join(", ")
                        on: fold.w.focused === true
                        onActivated: { const h = fold.w.handle; Popups.closeAll(); CompositorService.focusWindow(h) }
                        tail: BarGlyphButton {
                            visible: CompositorService.can.windowClose
                            anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                            icon: "close"; label: "Close " + row.label
                            onActivated: CompositorService.closeWindow(fold.w.handle)
                        }
                    }
                }
            }
        }
    }
    PanelNote { width: root.contentWidth; big: true; visible: kept.ids.length === 0 && (root.clock >= 90 || !CompositorService.windowsPolled); text: "No windows open" }
    PanelItem {
        width: root.contentWidth
        icon: "grid"; label: "All apps"; quiet: true
        onActivated: {
            Popups.closeAll()
            Popups.dashboardScreen = root.screenName
            Popups.dashboardPage = "launcher"
            Popups.dashboardOpen = true
        }
    }
}
