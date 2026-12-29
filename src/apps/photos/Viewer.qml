import QtQuick
import Quickshell
import "../../"
import "../../mobile"
import "../kit"
import "photos.js" as Pics

// One picture, the whole screen. It grows out of its place on the page and goes back there. Sideways is the next one, two
// fingers or a double tap look closer, pulling it down puts it away.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property var app: null
    property var library: null
    property Item grid: null
    property bool open: false
    property bool bare: false           // nothing but the picture
    readonly property bool moving: way.running
    readonly property int current: list.currentIndex
    readonly property var one: { root.library?.count; return root.open || root.visible ? root.library?.at(root.current) ?? null : null }
    // Whose place on the page is empty meanwhile.
    readonly property int covers: root.visible ? root.current : -1
    property var _from: null
    visible: false
    enabled: root.open

    function look(grid, i) {
        root.grid = grid; root.library = grid.library; root.bare = false
        list.model = root.library.count
        list.currentIndex = i; list.positionViewAtIndex(i, ListView.SnapPosition)
        root._from = grid.place(i)
        root.visible = true; root.open = true
        flight.put(i)
        way.hold(0); way.run(1)
    }
    function close(speed) {
        if (!root.open) return
        root.open = false
        const it = list.currentItem
        flight.put(root.current)
        root.grid.bring(root.current)
        root._from = root.grid.place(root.current)
        way.run(0)
    }
    // The library was read again, or something went from it: the same picture stays, or the one after it comes.
    property string _path: ""
    onOneChanged: if (root.open && root.one && root.one.path && !root._sorting) root._path = root.one.path
    property bool _sorting: false
    Connections {
        target: root.library; enabled: root.open
        function onChanged() {
            const n = root.library.count
            if (n === 0) { root.open = false; way.hold(0); root.visible = false; return }
            const had = root.library.indexOf(root._path), i = had < 0 ? Math.min(root.current, n - 1) : had
            if (had === root.current && n === list.count) return
            root._sorting = true
            list.model = n; list.currentIndex = i; list.positionViewAtIndex(i, ListView.SnapPosition)
            root._sorting = false; root._path = root.library.at(i).path
        }
    }

    Glide { id: way; role: "release"; onSettled: if (!root.open) root.visible = false }
    // 0 on the page, 1 the whole screen; less while a finger pulls it down.
    property real pulled: 0
    readonly property real there: Math.max(0, Math.min(1, way.value)) * (1 - 0.6 * Math.min(1, root.pulled / root.height))

    Rectangle { anchors.fill: parent; color: PhoneLook.page; opacity: root.there }

    // The picture on its way, which is the small one until the large one has been read.
    Item {
        id: flight
        property var pic: null
        function put(i) { flight.pic = root.library.at(i) }
        readonly property real shape: flight.pic && flight.pic.width > 0 ? flight.pic.width / flight.pic.height : flight.pic && flight.pic.film ? 9 / 16 : 0.75
        readonly property real fullW: Math.min(root.width, root.height * flight.shape)
        readonly property real fullH: flight.fullW / flight.shape
        // From nowhere on the page it comes from the middle, a little smaller.
        readonly property var from: root._from || ({ x: root.width / 2 - flight.fullW * 0.4, y: root.height / 2 - flight.fullH * 0.4, width: flight.fullW * 0.8, height: flight.fullH * 0.8 })
        readonly property real t: Math.max(0, Math.min(1, way.value))
        visible: way.running || way.value < 1
        x: from.x + ((root.width - fullW) / 2 - from.x) * t + pull.dx
        y: from.y + ((root.height - fullH) / 2 - from.y) * t + pull.dy
        width: from.width + (fullW - from.width) * t; height: from.height + (fullH - from.height) * t
        opacity: root._from ? 1 : t
        Image { anchors.fill: parent; asynchronous: true; cache: false; fillMode: Image.PreserveAspectCrop; retainWhileLoading: true
                source: flight.pic && root.visible ? Pics.small(flight.pic.path, flight.pic.changed, 720, 0, 0) : "" }
    }

    ListView {
        id: list
        visible: !flight.visible
        x: pull.dx; y: pull.dy; width: parent.width; height: parent.height
        scale: 1 - 0.25 * Math.min(1, root.pulled / root.height)
        orientation: ListView.Horizontal; snapMode: ListView.SnapOneItem; highlightRangeMode: ListView.StrictlyEnforceRange; highlightMoveDuration: 0
        boundsBehavior: Flickable.StopAtBounds
        spacing: root.theme.px(PhoneLook.pad)
        // The ones beside it are read ahead, once it stands still.
        cacheBuffer: flight.visible ? 0 : 1
        interactive: !currentItem || currentItem.near <= 1.01
        delegate: Item {
            id: page
            required property int index
            readonly property var one: { root.library?.count; return root.library?.at(page.index) ?? ({}) }
            readonly property bool film: page.one.film === true
            readonly property bool here: ListView.isCurrentItem
            readonly property alias near: zoom.near
            readonly property bool ready: pic.status === Image.Ready
            width: list.width; height: list.height; clip: near > 1.01
            onHereChanged: if (!here) zoom.back()
            Item {
                id: zoom
                property real near: 1
                property real dx: 0
                property real dy: 0
                function back() { near = 1; dx = 0; dy = 0 }
                function keep() { const mx = Math.max(0, (pic.paintedWidth * near - width) / 2), my = Math.max(0, (pic.paintedHeight * near - height) / 2); dx = Math.max(-mx, Math.min(mx, dx)); dy = Math.max(-my, Math.min(my, dy)) }
                anchors.fill: parent
                Image {
                    anchors.fill: parent; visible: !page.ready; asynchronous: true; cache: false; fillMode: Image.PreserveAspectFit
                    source: page.one.path ? Pics.small(page.one.path, page.one.changed, 720, 0, 0) : ""
                }
                Image {
                    id: pic
                    x: zoom.dx; y: zoom.dy; width: parent.width; height: parent.height; scale: zoom.near
                    fillMode: Image.PreserveAspectFit; asynchronous: true; cache: false; retainWhileLoading: true
                    // As sharp as the screen, and more once somebody looks closer.
                    readonly property int most: zoom.near > 1.01 && page.here ? 4096 : Math.round(Math.max(width, height) * Phone.fine)
                    source: page.one.path ? Pics.small(page.one.path, page.one.changed, Math.min(pic.most, Math.max(page.one.width, page.one.height) || pic.most), 0, 0) : ""
                }
            }
            PillButton {
                visible: page.film; anchors.centerIn: parent; width: height; height: root.theme.px(76); strong: true; glyph: "play"; name: "Play the film"
                onTapped: Quickshell.execDetached(["xdg-open", page.one.path])
            }
            TapHandler {
                onSingleTapped: if (!page.film) root.bare = !root.bare
                onDoubleTapped: p => { if (page.film) return; if (zoom.near > 1.01) zoom.back(); else { zoom.near = 3; zoom.dx = (page.width / 2 - p.position.x) * 2; zoom.dy = (page.height / 2 - p.position.y) * 2; zoom.keep(); root.bare = true } }
            }
            PinchHandler {
                target: null; enabled: !page.film
                property real _from: 1
                onActiveChanged: if (active) { _from = zoom.near; root.bare = true } else if (zoom.near < 1.05) zoom.back()
                onActiveScaleChanged: if (active) { zoom.near = Math.max(1, Math.min(10, _from * activeScale)); zoom.keep() }
            }
            DragHandler {
                target: null; enabled: zoom.near > 1.01
                property real _x: 0
                property real _y: 0
                onActiveChanged: if (active) { _x = zoom.dx; _y = zoom.dy }
                onActiveTranslationChanged: if (active) { zoom.dx = _x + activeTranslation.x; zoom.dy = _y + activeTranslation.y; zoom.keep() }
            }
        }
    }
    DragHandler {
        id: pull
        property real dx: 0
        property real dy: 0
        target: null; xAxis.enabled: false; enabled: root.open && !way.running && (!list.currentItem || list.currentItem.near <= 1.01) && !list.moving
        onActiveTranslationChanged: if (active) { dx = activeTranslation.x * 0.6; dy = Math.max(0, activeTranslation.y); root.pulled = dy }
        onActiveChanged: {
            if (active) return
            if (dy + centroid.velocity.y * 0.12 > root.height * 0.16) root.close()
            back.restart()
        }
    }
    ParallelAnimation {
        id: back
        Soft { target: pull; property: "dx"; to: 0; duration: Motion.softPage }
        Soft { target: pull; property: "dy"; to: 0; duration: Motion.softPage }
        Soft { target: root; property: "pulled"; to: 0; duration: Motion.softPage }
    }

    Item {
        id: over
        anchors.fill: parent
        opacity: root.bare ? 0 : root.there > 0.6 ? (root.there - 0.6) / 0.4 : 0
        visible: opacity > 0
        Behavior on opacity { enabled: !way.running && !pull.active && !back.running; NumberAnimation { duration: Motion.fadeOut } }
        PillButton { x: root.theme.px(PhoneLook.edge); y: root.theme.px(PhoneLook.tight); width: height; height: root.theme.px(52); fill: PhoneLook.nav; ink: PhoneLook.navInk; glyph: "back"; name: "Back"; onTapped: root.close() }
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter; y: root.theme.px(PhoneLook.tight)
            width: day.width + 2 * root.theme.px(PhoneLook.pad); height: root.theme.px(52); radius: height / 2; color: PhoneLook.nav
            Line { id: day; anchors.centerIn: parent; size: PhoneLook.text.small; weight: 500; color: PhoneLook.navInk; wrapMode: Text.NoWrap; text: root.one && root.one.time ? Pics.day(root.one.time, new Date()) + ", " + Pics.clock(root.one.time, root.app.h24) : "" }
        }
        Rectangle {
            anchors { bottom: parent.bottom; bottomMargin: root.theme.px(PhoneLook.tight); horizontalCenter: parent.horizontalCenter }
            width: parent.width - 2 * root.theme.px(PhoneLook.edge); height: root.theme.px(72); radius: height / 2; color: PhoneLook.nav
            MouseArea { anchors.fill: parent }
            Row {
                anchors.centerIn: parent
                readonly property var acts: [["share", "Share"], ["sliders", "Edit"], ["about", "About it"], ["bin", "Delete"]]
                Repeater {
                    model: parent.acts
                    PillButton {
                        required property var modelData
                        width: (over.width - 4 * root.theme.px(PhoneLook.edge)) / 4; height: root.theme.px(56); fill: "transparent"; ink: PhoneLook.navInk; glyph: modelData[0]; name: modelData[1]
                        onTapped: root.app.act(modelData[0], [root.one])
                    }
                }
            }
        }
    }
}
