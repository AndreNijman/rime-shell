import QtQuick
import "../"
import "../state"
import "../../"
import "../../components"
import "../../nexus"
import "../../services"

// The dashboard, grown out of the clock: its pages under one row of tabs. The
// page is Popups.dashboardPage, so every shortcut, IPC name and button that
// opened a page of the classic Dashboard opens the same one here.
//
// It is as wide on every page, so changing the page moves the marker and what
// is on the page, nothing else.
BarPanel {
    id: root
    title: "Dashboard, " + (root.tabs.find(t => t.key === root.page) || root.tabs[0]).label
    panelWidth: Math.min(root.theme.dashboardWidth, Math.max(root.theme.px(280), (root.bar ? root.bar.width : Screen.width) - root.theme.px(40)))
    gap: root.theme.px(12)
    focusItem: pages.page && pages.page.field ? pages.page.field : null

    readonly property var tabs: [
        { key: "home",     label: "Home",   file: "DashHomePage.qml" },
        { key: "stats",    label: "System", file: "DashSystemPage.qml" },
        { key: "agents",   label: "Agents", file: "DashAgentsPage.qml" },
        { key: "kanban",   label: "Tasks",  file: "DashTasksPage.qml" },
        { key: "phone",    label: "Phone",  file: "DashPhonePage.qml" },
        { key: "launcher", label: "Apps",   file: "DashAppsPage.qml" }
    ].filter(t => t.key !== "agents" || SettingsService.agentsEnabled === true)
    readonly property string page: root.tabs.some(t => t.key === Popups.dashboardPage) ? Popups.dashboardPage : "home"
    onPageChanged: if (root.shown && root.page === "launcher" && pages.page && pages.page.field) Qt.callLater(() => { if (pages.page && pages.page.field) pages.page.field.forceActiveFocus() })

    // The clock, and on Home the cover and the title, are the bar's own: they
    // travel here and back (DashFlyer.qml). 0 at the bar, 1 in place. The rest
    // fades by itself on closing, so that they can.
    ownFade: true
    // Never ahead of the black that covers the bar's own: they are at the bar
    // before its edge reaches them, so there are never two (Thaw's goes up to
    // the very edge of the screen).
    readonly property real away: root._there ? go.value : Math.min(go.value, root._cover)
    property bool _there: false          // it has opened: the black's height may change now
    property real _tall: 0               // where its lower edge was when it began to close
    readonly property real _cover: {
        const f = root.body ? root.body.frame : null
        if (!f || !root.bar) return 1
        const from = root.bar.barHeight, to = root.shown ? root.body.rest.y + root.body.rest.h : root._tall
        return to > from + 1 ? Math.max(0, Math.min(1, (f.y + f.h - from) / (to - from))) : 1
    }
    function _settle() { if (root.shown && root._cover > 0.999 && go.value > 0.999) root._there = true }
    on_CoverChanged: root._settle()
    property real fade: 1
    property int  trip: 0                // counts openings and closings: where things are now
    property bool _off: false            // the black is there to travel on
    Connections { target: root.body; function onReadyChanged() { if (root.shown && root.body.ready) root._off = true } }
    SpringFollower {
        id: go
        role: root.shown ? "plate" : "foldUp"; epsilon: 0.002
        onValueChanged: root._settle()
        target: root.shown && root._off ? 1 : 0
    }
    onShownChanged: {
        root.trip++
        if (!root.shown && root.body) root._tall = root.body.frame.y + root.body.frame.h
        root._there = false
        leave.stop()
        root._off = go.value > 0 || !root.body || root.body.ready
        if (root.shown) root.fade = 1
        else leave.start()
    }
    NumberAnimation { id: leave; target: root; property: "fade"; to: 0; duration: Motion.fadeOut }

    // Where something is inside this panel, by the layout: what is still
    // arriving is moved by transforms, which do not count.
    function within(item) {
        let x = 0, y = 0
        for (let p = item; p && p !== root; p = p.parent) { x += p.x; y += p.y }
        return Qt.point(x, y)
    }
    // The same for something in the bar, whose window starts where this one does.
    function overBar(item) {
        let x = -root.x, y = -root.y
        for (let p = item; p; p = p.parent) { x += p.x; y += p.y }
        return Qt.point(x, y)
    }

    Item {
        id: head
        width: root.contentWidth; height: root.theme.px(36)
        PanelTabs {
            id: tabs
            objectName: "dashTabs"
            bare: true; pages: true
            x: -root.theme.px(6)
            width: Math.min(root.theme.px(root.tabs.length > 5 ? 390 : 366), head.width - buttons.width - root.theme.px(8))
            anchors.verticalCenter: parent.verticalCenter
            // Out of the way of what travels past them.
            opacity: Math.max(0, Math.min(root.fade, 2.5 * (root.away - 0.15)))
            options: root.tabs
            current: root.page
            onPicked: key => Popups.dashboardPage = key
        }
        Item {
            id: clockSlot
            objectName: "dashClock"
            // On a panel too small for both, the tabs have the room.
            visible: tabs.x + tabs.width + root.theme.px(8) < x && x + width + root.theme.px(8) < buttons.x
            width: clock.words.implicitWidth; height: parent.height
            x: Math.round((head.width - width) / 2)
        }
        BarPart {
            id: buttons
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            width: row.width; height: row.height
            Row {
                id: row
                spacing: root.theme.px(4)
                opacity: root.fade
                BarGlyphButton {
                    icon: ScreenRecService.recording ? "record" : "screen"
                    color: ScreenRecService.recording ? Theme.danger : Theme.textSecondary
                    label: ScreenRecService.recording ? "Recording, " + ScreenRecService.elapsedDisplay : "Record the screen"
                    onActivated: { Popups.closeAll(); BarState.asked = root.screenName; Popups.barPanel = "record" }
                }
                BarGlyphButton {
                    icon: "sliders"; label: "Settings"
                    onActivated: { Popups.closeAll(); NexusState.openAt("", root.screenName) }
                }
            }
        }
        DashFlyer {
            id: clock
            objectName: "dashClockFlyer"
            panel: root; slot: clockSlot; from: "barTime"
            visible: clockSlot.visible
            readonly property alias words: time
            ServiceRef { service: Time; active: root.shown && SettingsService.clockSeconds }
            BarText {
                id: time
                anchors.centerIn: parent
                k: root.k
                text: Time.clock(SettingsService.clockSeconds)
                font.pixelSize: root.theme.fs(14); font.weight: 650
                color: Theme.textPrimary
            }
        }
    }
    PanelPages {
        id: pages
        width: root.contentWidth
        // Home fades its own cards: the cover and the title travel on.
        opacity: root.page === "home" ? 1 : root.fade
        panel: root
        pages: root.tabs
        current: root.page
        room: root.maxHeight - root.pad.top - root.pad.bottom - head.height - root.gap
    }
}
