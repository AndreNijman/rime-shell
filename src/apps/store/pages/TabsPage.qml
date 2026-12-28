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
    readonly property bool yours: root.app !== null && root.app.tab === 1

    HomePage { id: find; anchors.fill: parent; app: root.app; shown: root.shown && !root.yours; visible: !root.yours; spare: tabs.visible ? tabs.height + root.theme.px(16) : 0 }
    Loader {
        id: mine
        anchors.fill: parent; visible: root.yours; active: root.yours || item !== null
        sourceComponent: YoursPage { app: root.app; shown: root.shown && root.yours; spare: tabs.height + root.theme.px(16) }
    }
    readonly property ThemeSet theme: Phone.theme
    TabBar {
        id: tabs
        visible: root.yours || !find.searching && !find.typing
        x: root.theme.px(16); width: parent.width - 2 * x
        anchors { bottom: parent.bottom; bottomMargin: root.theme.px(6) }
        tabs: [{ label: "Find", glyph: "compass" }, { label: "Yours", glyph: "grid" }]
        counts: [0, Store.updates.length]
        current: root.yours ? 1 : 0
        onChosen: index => root.app.tab = index
    }
}
