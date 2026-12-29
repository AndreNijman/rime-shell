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
    readonly property bool moving: pages.moving
    readonly property bool coloured: !root.yours && find.coloured
    readonly property bool busy: find.searching || field.input.activeFocus
    // Back leaves the search first, then goes to Find.
    Connections { target: root.app; function onBottomed() { if (root.busy) find.end(); else root.app.tab = 0 } }
    onBusyChanged: root.seeking = root.busy && root.app.tab === 1

    TabView {
        id: pages
        anchors.fill: parent; current: root.yours ? 1 : 0
        HomePage { id: find; field: field; width: pages.width; height: pages.height; app: root.app; shown: root.shown && !root.yours; spare: root.spare }
        Loader {
            id: mine
            width: pages.width; height: pages.height; active: root.yours || item !== null
            sourceComponent: YoursPage { app: root.app; shown: root.shown && root.yours; spare: root.spare }
        }
    }
    readonly property real spare: tabs.visible ? root.height - tabs.y + root.theme.px(PhoneLook.gap) : 0
    readonly property ThemeSet theme: Phone.theme
    // On both pages, so it stays where it is when they change.
    Field {
        id: field
        visible: find.ready
        x: root.theme.px(PhoneLook.edge); width: parent.width - 2 * x
        anchors { bottom: parent.bottom; bottomMargin: root.spare > 0 ? root.spare : root.theme.px(PhoneLook.tight) }
        hint: "Search apps"; search: true
        input.inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
        onAccepted: if (find.found.length > 0) find.show(find.found[0])
    }
    TabBar {
        id: tabs
        visible: !root.busy
        x: root.theme.px(PhoneLook.edge); width: parent.width - 2 * x
        anchors { bottom: parent.bottom; bottomMargin: root.theme.px(PhoneLook.tight) }
        tabs: [{ label: "Find", glyph: "compass" }, { label: "Yours", glyph: "grid" }]
        counts: [0, Store.updates.length]
        current: root.yours ? 1 : 0
        onChosen: index => root.app.tab = index
    }
}
