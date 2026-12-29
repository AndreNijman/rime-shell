import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"

// The app's first page: Photos, Folders and Google, and the tabs to go between them.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property var app: null
    property bool shown: false
    signal back()
    readonly property int tab: root.app ? root.app.tab : 0
    readonly property bool moving: pages.moving || photos.moving
    readonly property real spare: root.theme.px(72 + PhoneLook.tight + PhoneLook.gap)
    // Back ends a search, then goes to the photos.
    Connections { target: root.app; function onBottomed() { if (photos.seeking) photos.end(); else root.app.tab = 0 } }

    TabView {
        id: pages
        anchors.fill: parent; current: root.tab
        PhotosPage { id: photos; width: pages.width; height: pages.height; app: root.app; shown: root.shown && root.tab === 0; below: root.spare }
        Loader { width: pages.width; height: pages.height; active: root.tab === 1 || item !== null; sourceComponent: FoldersPage { app: root.app; shown: root.shown && root.tab === 1; spare: root.spare } }
        Loader { width: pages.width; height: pages.height; active: root.tab === 2 || item !== null; sourceComponent: GooglePage { app: root.app; shown: root.shown && root.tab === 2; spare: root.spare } }
    }
    TabBar {
        visible: !photos.seeking && !(root.app && root.app.choosing)
        x: root.theme.px(PhoneLook.edge); width: parent.width - 2 * x
        anchors { bottom: parent.bottom; bottomMargin: root.theme.px(PhoneLook.tight) }
        tabs: [{ label: "Photos", glyph: "picture" }, { label: "Folders", glyph: "folder" }, { label: "Google", glyph: "cloud" }]
        current: root.tab
        onChosen: index => root.app.tab = index
    }
}
