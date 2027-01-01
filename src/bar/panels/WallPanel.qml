import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import "../"
import "../../"
import "../../components"
import "../../components/controls"
import "../../services"
import "../../services/wallpapers.js" as Wallpapers

// The wallpapers in the folder. A click puts one up; the arrows choose and
// Enter puts it up and closes. The colours Rime takes from it are under
// "Colours", the folder behind the folder button.
BarPanel {
    id: root
    panelWidth: Math.min(root.theme.px(760), (root.bar ? root.bar.width : Screen.width) - root.theme.px(40))
    focusItem: find.input

    readonly property var walls: Wallpapers.matching(WallpaperService.wallpapers, find.text)
    property bool   folder: false        // the path is being typed
    property bool   colours: false
    property string applied: ""          // the scheme the screen has now
    property bool   listed: false        // the folder has been read since opening
    readonly property bool stale: WallpaperService.currentWall !== "" && WallpaperService.scheme !== root.applied

    onOpened: {
        root.folder = false
        root.colours = false
        root.applied = WallpaperService.scheme
        root.listed = false
        find.text = ""
        WallpaperService.previewWall = ""
        WallpaperService.refresh()
        if (!WallpaperService.listProc.running) root._show()
    }
    Connections { target: WallpaperService; enabled: root.shown; function onWallpapersChanged() { root._show() } }
    function _show() {
        root.listed = true
        const i = WallpaperService.wallpapers.indexOf(WallpaperService.currentWall)
        if (i < 0) return
        WallpaperService.previewWall = WallpaperService.currentWall
        Qt.callLater(() => view.positionViewAtIndex(i, GridView.Center))
    }
    function put(path) {
        if (path === "" || WallpaperService.applying) return false
        root.applied = WallpaperService.scheme
        WallpaperService.previewWall = path
        WallpaperService.apply(path)
        return true
    }
    function move(d) {
        const n = root.walls.length
        if (n === 0) return
        let i = root.walls.indexOf(WallpaperService.previewWall)
        if (Math.abs(d) === 1 || i < 0) i = Wallpapers.step(root.walls, WallpaperService.previewWall, d)
        else if (i + d >= 0 && i + d < n) i += d
        WallpaperService.previewWall = root.walls[i]
        view.positionViewAtIndex(i, GridView.Contain)
    }

    PanelHead {
        width: root.contentWidth; text: "Wallpaper"
        PanelButton {
            objectName: "wallApply"
            visible: root.stale; tone: "go"; interactive: !WallpaperService.applying
            text: "Apply"; label: "Apply the new colours"
            onActivated: root.put(WallpaperService.currentWall)
        }
        PanelBusy { anchors.verticalCenter: parent.verticalCenter; running: WallpaperService.applying && root.shown }
        PanelButton { objectName: "wallColours"; text: "Colours"; label: "Colours: " + WallpaperService.scheme; Accessible.checkable: true; Accessible.checked: root.colours; onActivated: root.colours = !root.colours }
        BarGlyphButton {
            objectName: "wallFolder"
            implicitWidth: root.theme.px(28)
            icon: root.folder ? "close" : "folder"; label: root.folder ? "Back to the search" : "Choose the folder"
            onActivated: {
                root.folder = !root.folder
                if (root.folder) { path.text = WallpaperService.wallpaperDir; path.focusIt(); path.input.selectAll() }
                else find.focusIt()
            }
        }
    }
    PanelTabs {
        visible: root.colours
        width: root.contentWidth
        options: WallpaperService.schemes.map(s => ({ key: s, label: s.charAt(0).toUpperCase() + s.slice(1).replace("-", " ") }))
        current: WallpaperService.scheme
        onPicked: key => WallpaperService.scheme = key
    }
    BarPart {
        width: root.contentWidth; height: root.theme.px(32)
        PanelField {
            id: find
            objectName: "wallSearch"
            width: parent.width; visible: !root.folder
            label: "Search wallpapers"; icon: "search"
            Keys.onPressed: function (event) {
                InputModality.key(event)
                const d = { [Qt.Key_Left]: -1, [Qt.Key_Right]: 1, [Qt.Key_Up]: -view.columns, [Qt.Key_Down]: view.columns }[event.key]
                event.accepted = true
                if (d !== undefined) {
                    if (event.key === Qt.Key_Up && view.currentIndex < view.columns) { event.accepted = false; return }
                    root.move(d)
                }
                else if (event.key === Qt.Key_Escape && find.text !== "") find.text = ""
                else event.accepted = false
            }
            onAccepted: if (root.put(Wallpapers.chosen(root.walls, WallpaperService.previewWall))) Popups.wallpaperOpen = false
        }
        PanelField {
            id: path
            width: parent.width; visible: root.folder
            label: "Folder"
            Keys.onEscapePressed: { root.folder = false; find.focusIt() }
            onAccepted: {
                WallpaperService.wallpaperDir = path.text
                WallpaperService.refresh()
                root.folder = false
                find.focusIt()
            }
        }
    }
    PanelNote {
        visible: root.walls.length === 0
        width: root.contentWidth; big: true
        busy: !root.listed && root.shown
        text: !root.listed ? "" : find.text !== "" ? "Nothing found" : "No wallpapers in " + WallpaperService.wallpaperDir
    }
    GridView {
        id: view
        objectName: "wallGrid"
        x: -root.theme.px(5)
        readonly property int columns: Math.max(2, Math.floor(root.contentWidth / root.theme.px(170)))
        width: root.contentWidth + root.theme.px(10)
        height: Math.min(contentHeight, root.theme.px(430), root.maxHeight - root.pad.top - root.pad.bottom - root.theme.px(root.colours ? 130 : 84))
        visible: root.walls.length > 0
        cellWidth: Math.floor(width / columns); cellHeight: Math.round((cellWidth - root.theme.px(10)) * 9 / 16) + root.theme.px(10)
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height + 1
        clip: interactive
        model: root.walls
        delegate: Item {
            id: cell
            required property string modelData
            readonly property string name: modelData.split("/").pop().replace(/\.[^/.]+$/, "")
            readonly property bool current: WallpaperService.currentWall === modelData
            readonly property bool chosen: WallpaperService.previewWall === modelData
            width: view.cellWidth; height: view.cellHeight
            BarPart {
                anchors { fill: parent; margins: root.theme.px(5) }
                RimePressable {
                    id: press
                    objectName: "wall:" + cell.name
                    anchors.fill: parent
                    radius: root.theme.px(12)
                    activeFocusOnTab: false; focusOnPress: false
                    pressedScale: Motion.reduced ? 1 : 0.955
                    Accessible.name: cell.name + (cell.current ? ", in use" : "")
                    onActivated: root.put(cell.modelData)
                    ClippingRectangle {
                        anchors.fill: parent; radius: press.radius; color: Theme.surfaceRaised
                        Image {
                            anchors.fill: parent
                            source: "file://" + cell.modelData
                            sourceSize.width: Math.ceil(2 * width)
                            fillMode: Image.PreserveAspectCrop; asynchronous: true
                            opacity: status === Image.Ready ? 1 : 0
                            Behavior on opacity { MotionFade { role: "fadeIn" } }
                        }
                    }
                    Rectangle {
                        anchors { fill: parent; margins: -root.theme.px(4) }
                        radius: press.radius + root.theme.px(4)
                        color: "transparent"; border.width: 2
                        border.color: cell.current ? Theme.active : Theme.outlineStrong
                        opacity: cell.current || cell.chosen ? 1 : 0
                        Behavior on opacity { MotionFade { role: "state" } }
                    }
                }
                BarTooltip { target: press; text: cell.name; shown: press.hovered && !press.pressed }
            }
        }
    }
}
