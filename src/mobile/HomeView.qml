import QtQuick
import QtQuick.Shapes
import "../"
import "gestures.js" as Gestures

// The home screen: the time, the apps where they were put, the dock, and a way
// into all the others. Up is the drawer, down is the shade, from anywhere on it.
Item {
    id: root

    readonly property ThemeSet theme: Phone.theme
    // The arrival: the content comes up a little as it fades in.
    property real shown: 1

    DragHandler {
        id: drag
        target: null
        // Under an open panel's last few pixels this is still here, and it would
        // take the panel's own drag from it.
        enabled: root.carrying === null && (active || !MobileState.drawerOpen && !MobileState.shadeOpen)
        xAxis.enabled: false
        grabPermissions: PointerHandler.CanTakeOverFromAnything
        property real speed: 0
        onActiveTranslationChanged: {
            if (!active) return
            speed = centroid.velocity.y / Phone.height
            const dy = activeTranslation.y
            if (dy < 0) { MobileState.dragDrawer(-dy / (Phone.height * MobileState.drawerReach)); MobileState.dragShade(0) }
            else { MobileState.dragShade(dy / (Phone.height * MobileState.shadeReach)); MobileState.dragDrawer(0) }
        }
        onActiveChanged: {
            if (active) return
            if (MobileState.shade > 0) MobileState.setShade(Gestures.panelRelease(MobileState.shade, speed, false), speed)
            else if (MobileState.drawer > 0) MobileState.setDrawer(Gestures.panelRelease(MobileState.drawer, -speed, false), -speed)
        }
    }

    Column {
        id: clock
        anchors { top: parent.top; topMargin: Phone.statusHeight + root.theme.px(32); left: parent.left; leftMargin: root.theme.px(28) }
        spacing: root.theme.px(4)
        Text {
            text: Time.clock(false, false)
            color: Theme.textPrimary
            font.family: Theme.fontMono; font.pixelSize: root.theme.fs(78); font.weight: Font.Light
            font.letterSpacing: -root.theme.px(4); font.features: { "tnum": 1 }
        }
        Text {
            x: root.theme.px(4)
            text: Time.format("dddd, d MMMM")
            color: Theme.textPrimary
            font.family: Theme.fontUi; font.pixelSize: root.theme.fs(17); font.weight: Font.Medium
        }
    }

    // Four across, five up from the dock. What is carried hangs from the finger,
    // and the place it would land in is marked.
    readonly property real cellW: (width - 2 * root.theme.px(18)) / HomeLayout.columns
    readonly property real cellH: root.theme.px(98)
    readonly property real floorY: dock.y - root.theme.px(12)
    property var carrying: null         // the tile
    property point finger
    readonly property var over: {
        if (!root.carrying) return null
        const x = root.finger.x, y = root.finger.y
        if (y > dock.y) return { dock: Math.max(0, Math.min(3, Math.floor((x - row.x) / (row.width / 4)))) }
        return { c: Math.max(0, Math.min(HomeLayout.columns - 1, Math.floor((x - root.theme.px(18)) / root.cellW))),
                 r: Math.max(0, Math.min(HomeLayout.rows - 1, Math.floor((root.floorY - y) / root.cellH))) }
    }
    function spot(place) {
        return place.dock !== undefined ? Qt.point(row.x + place.dock * row.width / 4, dock.y + row.y)
                                        : Qt.point(root.theme.px(18) + place.c * root.cellW, root.floorY - (place.r + 1) * root.cellH)
    }
    function drop(from) {
        const to = root.over
        root.carrying = null
        if (to) HomeLayout.move(from, to)
    }

    component Placed: AppTile {
        id: tile
        required property var modelData
        entry: modelData.entry ?? null
        apps: modelData.apps ?? []; folderName: modelData.name ?? ""
        movable: true
        opacity: root.carrying === tile ? 0 : 1
        onOpened: { HomeLayout.settle(); if (folder) MobileState.openSheet("folder", modelData.place) }
        onLifted: root.carrying = tile
        onCarried: (x, y) => root.finger = root.mapFromItem(null, x, y)
        onDropped: root.drop(modelData.place)
    }
    Rectangle {
        visible: root.over !== null
        readonly property point at: root.over ? root.spot(root.over) : Qt.point(0, 0)
        readonly property real wide: root.over && root.over.dock !== undefined ? row.width / 4 : root.cellW
        x: at.x + (wide - width) / 2; y: at.y - root.theme.px(2)
        width: root.theme.px(70); height: width; radius: root.theme.px(23); z: 1
        color: Qt.alpha(Theme.textPrimary, 0.16); border.width: root.theme.px(2); border.color: Theme.textPrimary
    }
    Repeater {
        model: HomeLayout.cells
        Placed {
            width: root.cellW; height: root.cellH - root.theme.px(6)
            x: root.spot(modelData.place).x; y: root.spot(modelData.place).y
        }
    }

    // The dock grows out of the bottom edge: its shoulders are hollow.
    Item {
        id: dock
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: Phone.navHeight + root.theme.px(136)
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                readonly property real u: root.theme.scale
                strokeWidth: -1; fillColor: Theme.surfaceBase
                startX: 0; startY: dock.height
                PathLine { x: 0; y: dock.height - 16 * root.theme.scale }
                PathArc { x: 18 * root.theme.scale; y: dock.height - 36 * root.theme.scale; radiusX: 20 * root.theme.scale; radiusY: radiusX; direction: PathArc.Counterclockwise }
                PathLine { x: 18 * root.theme.scale; y: 32 * root.theme.scale }
                PathArc { x: 50 * root.theme.scale; y: 0; radiusX: 32 * root.theme.scale; radiusY: radiusX }
                PathLine { x: dock.width - 50 * root.theme.scale; y: 0 }
                PathArc { x: dock.width - 18 * root.theme.scale; y: 32 * root.theme.scale; radiusX: 32 * root.theme.scale; radiusY: radiusX }
                PathLine { x: dock.width - 18 * root.theme.scale; y: dock.height - 36 * root.theme.scale }
                PathArc { x: dock.width; y: dock.height - 16 * root.theme.scale; radiusX: 20 * root.theme.scale; radiusY: radiusX; direction: PathArc.Counterclockwise }
                PathLine { x: dock.width; y: dock.height }
            }
        }
        Item {
            id: row
            anchors { left: parent.left; right: parent.right; leftMargin: root.theme.px(30); rightMargin: root.theme.px(30) }
            y: root.theme.px(8); height: root.theme.px(68)
            Repeater {
                model: HomeLayout.dock
                Placed { named: false; width: row.width / 4; x: modelData.place.dock * width }
            }
        }
        TouchButton {
            anchors { left: parent.left; right: parent.right; leftMargin: root.theme.px(34); rightMargin: root.theme.px(34) }
            y: root.theme.px(82); height: Phone.touch
            fill: Theme.surfaceHigh
            glyph: "󰍉"; label: "Search apps"
            ink: Theme.textSecondary
            onTapped: { MobileState.setDrawer(true); MobileState.searchAsked() }
        }
    }

    // What is in the hand, above the finger so that it can be seen.
    Item {
        visible: root.carrying !== null; z: 2
        width: root.theme.px(58); height: width; scale: 1.1
        x: root.finger.x - width / 2; y: root.finger.y - height
        AppIcon { anchors.fill: parent; visible: root.carrying !== null && !root.carrying.folder; entry: root.carrying ? root.carrying.entry : null }
        Rectangle { anchors.fill: parent; radius: width * 0.33; visible: root.carrying !== null && root.carrying.folder; color: Theme.surfaceHigh
            Text { anchors.centerIn: parent; text: "󰉋"; color: Theme.textPrimary; font.family: Theme.fontIcon; font.pixelSize: root.theme.fs(28) } }
    }
}
