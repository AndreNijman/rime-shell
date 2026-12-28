import QtQuick
import "../"
import "../services"
import "gestures.js" as Gestures

// The home screen: the time, the apps where they were put, the dock, and a way
// into all the others. Up is the drawer, down is the shade, from anywhere on it.
Item {
    id: root

    readonly property ThemeSet theme: Phone.theme
    // Out of the lock: 1 as the PIN pad left it, and from there the clock goes to
    // its place while the rest comes up in rows, the upper ones a little ahead;
    // so it does as an app leaves (MobileState.homeLow). They all land together.
    property real arriving: 0
    function low(row) { return MobileState.homeLow(row) + root.theme.scale * (60 + 46 * row) * root.arriving }
    readonly property bool searchPressed: search.pressed
    readonly property real restOpacity: rest.opacity
    readonly property real dockLow: root.low(4)

    Pull {
        id: drag
        // Under an open panel's last few pixels this is still here, and it would
        // take the panel's own drag from it.
        enabled: root.carrying === null && (active || !MobileState.drawerOpen && !MobileState.shadeOpen && MobileState.sheet === "")
        // One of them may still be on its way out: it is taken from there. In
        // screens, the shade down and the drawer up.
        property real from: 0
        onActiveChanged: if (active) from = MobileState.shade > 0 ? MobileState.shade * MobileState.shadeReach : -MobileState.drawer * MobileState.drawerReach
        onPulled: by => {
            const at = from + by / Phone.height
            if (at < 0) { MobileState.dragDrawer(-at / MobileState.drawerReach); MobileState.dragShade(0) }
            else { MobileState.dragShade(at / MobileState.shadeReach); MobileState.dragDrawer(0) }
        }
        onLifted: vy => {
            const speed = vy / Phone.height
            if (MobileState.shade > 0) MobileState.setShade(Gestures.panelRelease(MobileState.shade, speed / MobileState.shadeReach), speed)
            else if (MobileState.drawer > 0) MobileState.setDrawer(Gestures.panelRelease(MobileState.drawer, -speed / MobileState.drawerReach), -speed)
        }
    }

    // Where an app is, on its own or in a folder.
    function iconOf(entry) {
        const all = HomeLayout.dock.concat(HomeLayout.cells)
        const seen = entry ? all.find(m => m && m.entry === entry) ?? all.find(m => m && (m.apps ?? []).indexOf(entry) >= 0) : null
        if (!seen) return null
        const at = root.spot(seen.place), size = root.theme.px(62)
        return { x: at.x + root.wide(seen.place) / 2, y: at.y + root.theme.px(4) + size / 2, size: size, docked: seen.place.dock !== undefined }
    }
    Component.onCompleted: MobileState.iconOf = root.iconOf

    // Four across, five up from the dock. What is carried hangs from the finger,
    // and the place it would land in is marked.
    readonly property real iconX: root.theme.px(26)         // of the first column
    readonly property real cellW: (width - 2 * root.iconX - root.theme.px(62)) / (HomeLayout.columns - 1)
    readonly property real side: root.iconX + root.theme.px(31) - root.cellW / 2
    readonly property real cellH: root.theme.px(102)
    readonly property real floorY: dock.y - root.theme.px(28)
    readonly property real dockW: (dock.width - root.theme.px(68)) / 4
    function wide(place) { return place.dock !== undefined ? root.dockW : root.cellW }
    property var carrying: null         // the tile
    property point finger
    readonly property var over: {
        if (!root.carrying) return null
        const x = root.finger.x, y = root.finger.y
        if (y > dock.y) return { dock: Math.max(0, Math.min(3, Math.floor((x - row.x - dock.x) / root.dockW))) }
        return { c: Math.max(0, Math.min(HomeLayout.columns - 1, Math.floor((x - root.side) / root.cellW))),
                 r: Math.max(0, Math.min(HomeLayout.rows - 1, Math.floor((root.floorY - y) / root.cellH))) }
    }
    function spot(place) {
        return place.dock !== undefined ? Qt.point(dock.x + row.x + place.dock * root.dockW, dock.y + row.y)
                                        : Qt.point(root.side + place.c * root.cellW, root.floorY - (place.r + 1) * root.cellH)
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
        movable: true; onPicture: true
        opacity: root.carrying === tile ? 0 : 1
        onOpened: { HomeLayout.settle(); if (folder) MobileState.openSheet("folder", modelData.place) }
        onLifted: root.carrying = tile
        onCarried: (x, y) => root.finger = root.mapFromItem(null, x, y)
        onDropped: root.drop(modelData.place)
    }

    BigClock { id: clock; pin: 1; home: 1 - root.arriving }
    Text {
        x: root.theme.px(36); y: root.theme.px(222)
        opacity: rest.opacity
        text: Time.format("ddd d MMMM")
        color: PhoneLook.overPicture; style: Text.Outline; styleColor: PhoneLook.wordEdge
        font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.heading); font.weight: Font.DemiBold; font.letterSpacing: -0.02 * root.theme.fs(PhoneLook.text.heading)
    }

    Item {
        id: rest
        width: root.width; height: root.height
        opacity: Math.max(0, Math.min(1, (0.62 - root.arriving) / 0.39))

        Rectangle {
            visible: root.over !== null
            readonly property point at: root.over ? root.spot(root.over) : Qt.point(0, 0)
            x: at.x + (root.over ? root.wide(root.over) - width : 0) / 2; y: at.y - root.theme.px(2)
            width: root.theme.px(74); height: width; radius: root.theme.px(PhoneLook.corner.card); z: 1
            color: Qt.alpha(PhoneLook.overPicture, 0.16); border.width: root.theme.px(2); border.color: PhoneLook.overPicture
        }
        Repeater {
            model: HomeLayout.cells
            Placed {
                width: root.cellW; height: root.cellH - root.theme.px(6)
                x: root.spot(modelData.place).x
                y: root.spot(modelData.place).y; low: root.low(Math.max(0, 3 - modelData.place.r))
            }
        }

        HomeStack {
            readonly property var at: HomeLayout.stackAt
            visible: at !== null && count > 0 && root.floorY > root.cellH * HomeLayout.rows
            whole: rest.opacity === 1 && root.opacity === 1
            readonly property real from: at === null || at.c === 0 ? root.theme.px(PhoneLook.edge) : root.iconX + at.c * root.cellW - root.theme.px(14)
            readonly property real to: at === null || at.c + at.wide === HomeLayout.columns ? root.width - root.theme.px(PhoneLook.edge) : root.iconX + (at.c + at.wide) * root.cellW - root.theme.px(14)
            x: from; width: to - from; height: implicitHeight
            y: root.floorY - ((at?.r ?? 0) + 2) * root.cellH + root.theme.px(24) + root.low(0)
        }

        // Solid, with bare icons on it, and the way into all the others at its end.
        // The white circle there is SearchField's, which grows out of it: here is
        // only what takes the tap, so that a swipe that starts on it is home's.
        Item {
            id: dock
            x: root.theme.px(PhoneLook.edge); width: parent.width - 2 * x; height: root.theme.px(72)
            y: parent.height - (Phone.navHeight - Phone.lip) - root.theme.px(114)
            Rectangle { y: root.dockLow; width: parent.width; height: parent.height; radius: height / 2; color: PhoneLook.nav }
            Item {
                id: row
                x: root.theme.px(39) - root.dockW / 2; y: root.theme.px(1); width: 4 * root.dockW; height: parent.height
                Repeater {
                    model: HomeLayout.dock
                    Placed { named: false; docked: true; low: root.dockLow; width: root.dockW; x: modelData.place.dock * width }
                }
            }
            TouchButton {
                id: search
                anchors { right: parent.right; rightMargin: root.theme.px(8); verticalCenter: parent.verticalCenter }
                width: root.theme.px(56); height: width
                name: SettingsService.navButtons ? "All apps" : "Search apps"
                // With the buttons there is no swipe up: it is the list first then, and the keyboard with a second tap.
                onTapped: { MobileState.setDrawer(true); if (!SettingsService.navButtons) MobileState.searchAsked() }
            }
        }

        // What is in the hand, above the finger so that it can be seen.
        Item {
            visible: root.carrying !== null; z: 2
            width: root.theme.px(62); height: width; scale: 1.1
            x: root.finger.x - width / 2; y: root.finger.y - height
            AppIcon { anchors.fill: parent; visible: root.carrying !== null && !root.carrying.folder; entry: root.carrying ? root.carrying.entry : null }
            Rectangle { anchors.fill: parent; radius: width * 0.33; visible: root.carrying !== null && root.carrying.folder; color: PhoneLook.iconGround
                Text { anchors.centerIn: parent; text: "󰉋"; color: PhoneLook.icon; font.family: Theme.fontIcon; font.pixelSize: root.theme.fs(28) } }
        }
    }
}
