import QtQuick
import "../../kit"
import "../"
import "."
import "../../../"
import "../../../mobile"

// The app's first page: Find and Yours, and the tabs to go between them.
Item {
    id: root
    property var app: null
    property bool shown: false
    signal back()
    readonly property bool yours: root.app !== null && root.app.tab === 1 && !root.seeking
    // Searching from Yours happens on Find, and ends back on Yours.
    property bool seeking: false
    readonly property bool busy: find.searching || find.typing
    // Back leaves the search first, then goes to Find.
    Connections { target: root.app; function onBottomed() { if (root.busy) find.end(); else root.app.tab = 0 } }
    onBusyChanged: if (!root.busy) root.seeking = false

    HomePage { id: find; anchors.fill: parent; app: root.app; shown: root.shown && !root.yours; visible: !root.yours; spare: tabs.visible ? tabs.height + root.theme.px(12) : 0 }
    Loader {
        id: mine
        anchors.fill: parent; visible: root.yours; active: root.yours || item !== null
        sourceComponent: YoursPage { app: root.app; shown: root.shown && root.yours; spare: tabs.height + root.theme.px(12); onSeek: { root.seeking = true; find.begin() } }
    }
    readonly property ThemeSet theme: Phone.theme
    TabBar {
        id: tabs
        visible: !root.busy
        width: parent.width; anchors.bottom: parent.bottom
        tabs: [{ label: "Find", glyph: "compass" }, { label: "Yours", glyph: "grid" }]
        counts: [0, Store.updates.length]
        current: root.yours ? 1 : 0
        onChosen: index => root.app.tab = index
    }
}
