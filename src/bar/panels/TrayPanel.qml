import QtQuick
import QtQml.Models
import Quickshell
import Quickshell.Services.SystemTray
import "../"
import "../../"
import "../../components/controls"

// The apps running in the background, and an app's own menu in the same place,
// one page for each level. A press is the app's own click; the arrow, or the
// right button, opens its menu.
BarPanel {
    id: root
    panelWidth: root.theme.px(300)

    readonly property var items: SystemTray.items.values
    Kept { id: kept; source: root.items }

    // The menu that is open: the item it belongs to, and the way down to here,
    // [{menu, name}], outermost first.
    property var item: null
    property var way: []
    property int _front: 0
    property real _held: 0               // the height before this page
    readonly property var pages: [first, second]
    readonly property bool inMenu: root.way.length > 0

    onOpened: root.reset()
    onClosed: { root.reset(); kept.clear() }
    onItemsChanged: if (root.item && !root.items.includes(root.item)) root.reset()
    function reset() { root.item = null; root.way = []; first.at = null; second.at = null }

    function nameOf(it) { return it ? it.tooltipTitle || it.title || it.id || "Background app" : "" }
    function show(way, side) {
        const next = 1 - root._front
        root._held = stage.height
        root.pages[next].slow = false
        root.pages[next].at = way[way.length - 1]
        root.pages[next].side = side
        root._front = next
        root.way = way
        root.pages[next].forceActiveFocus()
        Qt.callLater(root.land)
    }
    // With the keyboard in use, on the page's first entry once there is one.
    function land() {
        const page = root.pages[root._front]
        if (!root.inMenu || !page.activeFocus || !InputModality.keyboard || page.entries.length === 0) return
        const all = root.targets()
        if (all.length > 0 && !all.some(c => c.activeFocus)) (all[1] || all[0]).forceActiveFocus(Qt.TabFocusReason)
    }
    function openMenu(it) { if (it && it.hasMenu) { root.item = it; root.show([{ menu: it.menu, name: root.nameOf(it) }], 1) } }
    function down(entry) { root.show(root.way.concat([{ menu: entry, name: root.plain(entry.text) }]), 1) }
    function up() {
        if (root.way.length > 1) { root.show(root.way.slice(0, -1), -1); return }
        const was = root.item
        root.item = null
        root.way = []
        for (let i = 0; i < rows.count; i++) if (rows.itemAt(i).it === was) rows.itemAt(i).focusIt()
    }
    // An icon by a name this computer does not have is drawn as a pink square:
    // none is better, and a row then shows the panel's own.
    function pictureOf(icon) {
        const s = String(icon || ""), named = /^image:\/\/icon\/([^?]+)$/.exec(s)
        return named && Quickshell.iconPath(decodeURIComponent(named[1]), true) === "" ? "" : s
    }
    function plain(text) { return String(text || "").replace(/\s+/g, " ").trim() }

    // Every level on the way stays open while a deeper one is shown: an app's
    // menu is thrown away once nobody has it open. It also tells when a level
    // has gone from the one above.
    Instantiator {
        id: levels
        model: root.way.length
        delegate: QtObject {
            id: level
            required property int index
            readonly property QsMenuOpener opener: QsMenuOpener { menu: root.way[level.index] ? root.way[level.index].menu : null }
            readonly property var entries: level.opener.children ? level.opener.children.values : []
            onEntriesChanged: Qt.callLater(root.check)
        }
    }
    function check() {
        for (let i = 0; i + 1 < root.way.length; i++) {
            const above = levels.objectAt(i), below = root.way[i + 1].menu
            if (!above || below && above.entries.includes(below) && below.hasChildren) continue
            root.show(root.way.slice(0, i + 1), -1)
            return
        }
    }

    Keys.onPressed: function (event) {
        const back = event.key === Qt.Key_Backspace || event.key === Qt.Key_Left
        if (root.inMenu && back) { root.up(); event.accepted = true }
        else if (!root.inMenu && event.key === Qt.Key_Menu) {
            for (let i = 0; i < rows.count; i++) if (rows.itemAt(i).holds) { root.openMenu(rows.itemAt(i).it); event.accepted = true; return }
        }
    }
    Keys.onEscapePressed: function (event) {
        event.accepted = root.inMenu
        if (root.inMenu) root.up()
    }

    component MenuPage: PanelPage {
        id: page
        property var at: null
        property bool slow: false        // the app has had time to answer
        readonly property var entries: opener.children ? opener.children.values : []
        readonly property bool marks: page.entries.some(e => !e.isSeparator && e.buttonType !== QsMenuButtonType.None)
        readonly property bool pictures: page.entries.some(e => !e.isSeparator && e.icon !== "")
        onEntriesChanged: Qt.callLater(root.land)
        width: parent ? parent.width : 0
        panel: root
        QsMenuOpener { id: opener; menu: page.at ? page.at.menu : null }

        BarPart {
            width: page.width; height: root.theme.px(32)
            BarGlyphButton {
                id: backButton
                objectName: "trayBack"
                anchors.verticalCenter: parent.verticalCenter
                icon: "back"; label: "Back"; iconSize: root.theme.px(16)
                onActivated: root.up()
            }
            BarText {
                anchors { left: backButton.right; leftMargin: root.theme.px(4); right: parent.right; rightMargin: root.theme.px(4); verticalCenter: parent.verticalCenter }
                k: root.k; text: page.at ? page.at.name : ""; textFormat: Text.PlainText; elide: Text.ElideRight
                font.pixelSize: root.theme.fs(15); font.weight: Font.DemiBold; color: Theme.textPrimary
                Accessible.role: Accessible.Heading; Accessible.name: text
            }
        }
        PanelList {
            width: page.width; spacing: root.theme.px(2)
            most: root.maxHeight - root.pad.top - root.pad.bottom - root.theme.px(42)
            Repeater {
                model: opener.children
                delegate: Loader {
                    id: place
                    required property var modelData
                    width: page.width
                    sourceComponent: modelData.isSeparator ? line : choice
                    Component {
                        id: line
                        BarPart {
                            height: root.theme.px(9)
                            Rectangle {
                                anchors { left: parent.left; right: parent.right; margins: root.theme.px(6); verticalCenter: parent.verticalCenter }
                                height: 1; color: Theme.surfaceSelected
                            }
                        }
                    }
                    Component {
                        id: choice
                        PanelItem {
                            label: root.plain(place.modelData.text)
                            picture: root.pictureOf(place.modelData.icon)
                            slot: page.marks || page.pictures
                            act: place.modelData.enabled
                            markable: place.modelData.buttonType !== QsMenuButtonType.None
                            radio: place.modelData.buttonType === QsMenuButtonType.RadioButton
                            marked: place.modelData.checkState === Qt.Checked
                            more: place.modelData.hasChildren
                            Keys.onRightPressed: function (event) {
                                event.accepted = place.modelData.hasChildren
                                if (event.accepted) root.down(place.modelData)
                            }
                            onActivated: {
                                if (place.modelData.hasChildren) { root.down(place.modelData); return }
                                place.modelData.triggered()
                                Popups.closeAll()
                            }
                        }
                    }
                }
            }
        }
        Timer { interval: 700; running: page.shown && page.entries.length === 0 && !page.slow; onTriggered: page.slow = true }
        PanelNote { width: page.width; big: true; visible: page.slow && page.entries.length === 0; text: "This menu is empty" }
    }

    // The entries come a moment after the page: the body waits for them rather
    // than shrinking first.
    Item {
        id: stage
        readonly property var front: root.inMenu ? root.pages[root._front] : null
        width: root.contentWidth
        height: !stage.front ? list.height : stage.front.entries.length === 0 && !stage.front.slow ? root._held : stage.front.height

        PanelPage {
            id: list
            width: parent.width
            panel: root; current: !root.inMenu; side: -1
            PanelHead { width: list.width; text: "Background apps" }
            PanelList {
                width: list.width; spacing: 0
                visible: kept.ids.length > 0
                most: root.maxHeight - root.pad.top - root.pad.bottom - root.theme.px(42)
                // A column of its own: the rows fold by themselves, the list need not slide them.
                Column {
                    width: parent.width
                    Repeater {
                        id: rows
                        model: ScriptModel { values: kept.ids }
                        PanelFold {
                            id: fold
                            required property var modelData
                            readonly property var kin: kept.row(modelData)
                            readonly property var it: fold.kin.gone ? null : fold.kin.thing
                            property string name: ""
                            property string face: ""
                            readonly property bool holds: row.holds
                            function focusIt() { row.focusIt() }
                            function second() { if (fold.it) fold.it.secondaryActivate() }
                            function roll(x, y) {
                                const sideways = Math.abs(x) > Math.abs(y)
                                if (fold.it) fold.it.scroll(sideways ? x : y, sideways)
                            }
                            // What it was called, while it folds away.
                            readonly property string _name: root.nameOf(fold.it)
                            readonly property string _face: fold.it ? root.pictureOf(fold.it.icon) : ""
                            on_NameChanged: if (fold.it) fold.name = fold._name
                            on_FaceChanged: if (fold.it) fold.face = fold._face
                            Component.onCompleted: { fold.name = fold._name; fold.face = fold._face }
                            width: list.width; gap: root.theme.px(4)
                            gone: fold.kin.gone
                            onFolded: kept.drop(modelData)

                            PanelRow {
                                id: row
                                readonly property bool holds: { let p = Window.activeFocusItem; while (p && p !== row) p = p.parent; return p === row }
                                width: fold.width
                                icon: "one"; picture: fold.face
                                label: fold.name
                                onActivated: {
                                    const it = fold.it
                                    if (!it) return
                                    if (it.onlyMenu) { root.openMenu(it); return }
                                    Popups.closeAll()
                                    it.activate()
                                }
                                tail: BarGlyphButton {
                                    objectName: "trayMenu"
                                    visible: fold.it !== null && fold.it.hasMenu
                                    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                                    icon: "forward"; iconSize: root.theme.px(15); label: "Menu of " + fold.name
                                    onActivated: root.openMenu(fold.it)
                                }
                            }
                            // The app's own wheel, on its icon; beside it the list scrolls.
                            Item {
                                x: root.theme.px(9); y: root.theme.px(8)
                                width: root.theme.px(32); height: width
                                WheelHandler {
                                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                                    orientation: Qt.Vertical | Qt.Horizontal
                                    onWheel: e => fold.roll(e.angleDelta.x, e.angleDelta.y)
                                }
                            }
                            TapHandler { acceptedButtons: Qt.RightButton; onTapped: root.openMenu(fold.it) }
                            TapHandler { acceptedButtons: Qt.MiddleButton; onTapped: fold.second() }
                        }
                    }
                }
            }
            PanelNote { width: list.width; big: true; visible: kept.ids.length === 0; text: "No apps in the background" }
        }
        MenuPage { id: first;  current: root.inMenu && root._front === 0 }
        MenuPage { id: second; current: root.inMenu && root._front === 1 }
    }
}
