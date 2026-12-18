import QtQuick
import "../"
import "../components"
import "../components/controls"
import "../nexus"

// ─────────────────────────────────────────────────────────────────────────────
// DashTabBar — the Dashboard's tab bar: its tabs, and at their end Settings —
// a slot of the same switcher, drawn and spaced like a tab, that opens the
// Nexus instead of switching the page (DashboardLayout.tabBar; TabSwitcher's
// `action` entries).
//
// One component so the Dashboard and tests/nav-geometry-test.qml lay out the
// SAME row.
// ─────────────────────────────────────────────────────────────────────────────
Item {
    id: row

    property string currentPage: ""
    signal picked(string key)

    readonly property alias tabs: tabBar
    function reset() { tabBar.reset() }

    implicitHeight: tabBar.implicitHeight
    // Over the page while the More menu is open, so the menu draws on it.
    z: moreLoader.item && moreLoader.item.open ? 2 : 0

    TabSwitcher {
        id: tabBar
        orientation: "horizontal"
        anchors.fill: parent
        currentPage: row.currentPage
        model:       DashboardLayout.tabBar   // declutter-route: dash-tabs
        onPageChanged: function (key) { row.picked(key) }
        // Settings: the Nexus, where it was last left; the Dashboard closes.
        onActionTriggered: function (key) {
            if (key === "more" && moreLoader.item) {
                if (moreLoader.item.open) moreLoader.item.hide()
                else moreLoader.item.show(InputModality.keyboard)
                return
            }
            if (key !== "settings") return
            Popups.dashboardOpen = false
            NexusState.openAt("", Popups.dashboardScreen)
        }
    }

    // Declutter shell: the More slot's menu of the pages it stands for
    // (DashMoreMenu). Not built without it. It spans the Dashboard below the
    // bar, so a click anywhere else closes it.
    Loader {
        id: moreLoader
        active: SettingsService.declutterShell   // declutter-route: dash-tabs
        width: row.width
        height: row.parent ? row.parent.height : row.height
        sourceComponent: DashMoreMenu {
            readonly property int _slot: DashboardLayout.tabBar.findIndex(t => t.key === "more")   // declutter-route: dash-tabs
            anchorX: (_slot + 0.5) * tabBar.hSlotWidth
            anchorY: tabBar.height
            currentPage: row.currentPage
            onChosen: function (key) { row.picked(key) }
            onDismissed: tabBar.forceActiveFocus()
        }
        Connections {
            target: Popups
            function onDashboardOpenChanged() { if (moreLoader.item) moreLoader.item.hide() }
        }
    }
}
