import QtQuick
import Quickshell
import "../"
import "../../"
import "../../components"
import "../../components/controls"
import "../../modules/Overview"
import "../../modules/Overview/overview.js" as O
import "../../services"

// Every workspace at once, its windows where they are (SUPER+Tab). The grid,
// its drag and its keys are modules/Overview/OverviewGrid.qml, as in the
// classic overview. What it can show is what the compositor tells:
//   Hyprland  ten fixed workspaces, windows in their boxes, live pictures
//   niri      this output's workspaces; windows by column and size, as icons
//   labwc     the workspaces, to go to; not where a window is, so the windows
//             are a list below, and a line says so
BarPanel {
    id: root
    panelWidth: Math.max(grid.width, root.told ? 0 : root.theme.px(520)) + 2 * root.pad.side
    gap: root.theme.px(12)
    focusItem: grid

    readonly property var  can: CompositorService.can
    readonly property bool fixed: CompositorService.workspaceSlots > 0
    readonly property bool told: root.can.windowGeometry || root.can.windowPlaces
    readonly property var  output: {
        const s = Quickshell.screens
        for (let i = 0; i < s.length; i++) if (s[i].name === root.screenName) return s[i]
        return s[0] || null
    }
    readonly property var mine: root.fixed ? [] : CompositorService.workspaces
        .filter(w => !w.output || w.output === root.screenName).sort((a, b) => a.idx - b.idx)
        .map((w, i) => ({ id: w.id, ref: w.ref, name: w.name || String(i + 1) }))
    readonly property int count: root.fixed ? O.PER_GROUP : root.mine.length
    readonly property int cols: root.fixed ? O.COLS : Math.max(1, Math.min(O.COLS, root.count))

    // The pictures start once the card has its shape and stay until it is gone:
    // starting them all under the fall is the hitch, dropping them at the start
    // of the close blanks them on the way out.
    property bool live: false
    onClockChanged: if (root.shown && root.clock > 0.4) root.live = true
    onOpened: if (root.clock > 0.4) root.live = true
    onClosed: root.live = false
    ServiceRef { service: CompositorService.windowsRef; active: root.shown || root.live }

    readonly property var boxes: {
        if (root.can.windowGeometry || !root.can.windowPlaces || !root.output) return null
        const lay = CompositorService.windowLayouts, by = {}, out = {}
        for (const w of CompositorService.windows) {
            const l = lay[w.handle]
            if (l) (by[w.workspaceId] = by[w.workspaceId] || []).push(Object.assign({ handle: w.handle }, l))
        }
        for (const ws in by) Object.assign(out, O.strip(by[ws], root.output.width, root.output.height))
        return out
    }
    // Last used on top, where the compositor gives no order of its own.
    readonly property var windows: {
        if (!root.boxes) return CompositorService.windows
        const lay = CompositorService.windowLayouts
        const order = CompositorService.windows.map(w => w.handle).sort((a, b) => (lay[b] ? lay[b].seen : 0) - (lay[a] ? lay[a].seen : 0))
        return CompositorService.windows.map(w => Object.assign({}, w, { recency: order.indexOf(w.handle) }))
    }

    BarPart {
        width: root.contentWidth; height: grid.height
        OverviewGrid {
            id: grid
            objectName: "overviewGrid"
            anchors.horizontalCenter: parent.horizontalCenter
            width: implicitWidth; height: implicitHeight
            plain: true
            theme: root.theme
            screen: root.output
            screens: Quickshell.screens
            live: root.live
            slots: root.fixed ? null : root.mine
            cols: root.cols
            places: root.boxes
            canMove: root.can.windowMove && root.told
            gap: root.theme.px(12)
            cell: {
                const w = root.output ? root.output.width : 1920, h = root.output ? root.output.height : 1080
                const rows = Math.max(1, Math.ceil(root.count / root.cols)), pad = 2 * root.pad.side
                return O.cellSize(w, h, w * 0.8 - pad, h * 0.62 - pad, grid.gap, 0.115, root.cols, rows)
            }
            activeId: root.fixed ? O.activeOn(CompositorService.workspaces, root.screenName)
                                 : (CompositorService.workspaces.find(w => w.isActive && (!w.output || w.output === root.screenName)) || { id: -1 }).id
            windows: root.told ? root.windows : []
            previewSources: CompositorService.previewSources
            wallpaper: WallpaperService.currentWall !== "" ? WallpaperService.currentWall : Quickshell.env("HOME") + "/.curr_wall_static.jpg"
            onDone: Popups.closeAll()
            Keys.onPressed: function (event) {
                InputModality.key(event)
                // Escape puts a window that is being dragged back first.
                if (event.key === Qt.Key_Escape && grid.dragging) grid.cancelDrag()
                else if (!grid.press(event)) return
                event.accepted = true
            }
        }
    }

    // What is under the pointer, and before that what one can do here.
    BarPart {
        visible: root.told
        width: root.contentWidth; height: note.implicitHeight
        BarText {
            id: note
            width: parent.width; k: root.k
            horizontalAlignment: Text.AlignHCenter; elide: Text.ElideMiddle
            text: grid.dragging || grid.hoverWin || grid.hoverIndex >= 0 || grid.keyboardSel ? grid.caption
                : "Click a workspace to go there. Drag a window to move it."
            color: Theme.textSecondary; font.pixelSize: root.theme.fs(12); font.weight: Font.Normal
        }
    }

    // Where the compositor does not say which workspace a window is on.
    BarPart {
        visible: !root.told
        width: root.contentWidth; height: untold.height
        Column {
            id: untold
            width: parent.width; spacing: root.theme.px(10)
            BarText {
                objectName: "overviewUntold"
                width: parent.width; k: root.k; wrapMode: Text.WordWrap; horizontalAlignment: Text.AlignHCenter
                text: "Click a workspace to go there. " + (CompositorService.displayName || "This session")
                    + " does not tell where a window is, so windows can't be shown on their workspace or moved from here."
                color: Theme.textSecondary; font.pixelSize: root.theme.fs(12); font.weight: Font.Normal
            }
            Flickable {
                width: parent.width; height: Math.min(contentHeight, root.theme.px(132))
                contentHeight: open.height; clip: true; boundsBehavior: Flickable.StopAtBounds
                Flow {
                    id: open
                    width: parent.width; spacing: root.theme.px(6)
                    Repeater {
                        model: root.told ? [] : CompositorService.windows
                        delegate: Rectangle {
                            id: win
                            required property var modelData
                            width: (open.width - open.spacing) / 2; height: root.theme.px(40); radius: root.theme.px(11)
                            color: go.hovered || go.activeFocus ? Theme.surfaceOverlay : Theme.surfaceRaised
                            RimePressable {
                                id: go
                                anchors { fill: parent; rightMargin: root.theme.px(36) }
                                radius: win.radius; pressedScale: 1
                                Accessible.name: "Go to " + win.modelData.title
                                onActivated: { CompositorService.focusWindow(win.modelData.handle); Popups.closeAll() }
                                Image {
                                    id: face
                                    x: root.theme.px(10); anchors.verticalCenter: parent.verticalCenter
                                    width: root.theme.px(20); height: width; sourceSize: Qt.size(width * 2, height * 2)
                                    source: IconService.forEntry(DesktopEntries.heuristicLookup(win.modelData.appId))
                                }
                                BarText {
                                    anchors { left: face.right; leftMargin: root.theme.px(10); right: parent.right; verticalCenter: parent.verticalCenter }
                                    k: root.k; text: win.modelData.title || grid.appName(win.modelData); elide: Text.ElideRight; color: Theme.textPrimary
                                }
                                RimeFocusRing { target: go }
                            }
                            BarGlyphButton {
                                anchors { right: parent.right; rightMargin: root.theme.px(4); verticalCenter: parent.verticalCenter }
                                icon: "close"; label: "Close " + win.modelData.title; iconSize: root.theme.px(14)
                                onActivated: CompositorService.closeWindow(win.modelData.handle)
                            }
                        }
                    }
                }
            }
        }
    }
}
