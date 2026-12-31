import QtQuick
import "../"
import "../components"
import "../components/controls"
import "../components/config"

// ─────────────────────────────────────────────────────────────────────────────
// SettingsHost — the settings app's body: the navigation, the page header and
// the page stack, one LazyPage per PageRegistry page (UI/UX roadmap v3 Phase
// 19). Nexus is the window and the sheet around it; this is what is inside.
//
// It was inline in Nexus while the Dashboard's Config tab (ShellConfig) was a
// SECOND host of every page — two instances of each page, two sets of staged
// state (KeybindService's two `_pending` maps), and a settings app inside the
// operational Dashboard, which the IA rules say it is not. Phase 19 removed
// that tab; this Item is the one host left, and being an Item rather than a
// window, it is also what the offscreen suites (settings-staged, nav-geometry)
// lay out instead of a stand-in.
//
// The host window binds `page` and `live` and answers the two signals:
//     SettingsHost {
//         page: NexusState.page;  live: <window on screen and live>
//         onPageSelected: id => NexusState.page = id
//         onCloseRequested: NexusState.close()
//     }
//
// It also hosts the ONE apply bar (CfgApplyBar). A page that holds a draft
// declares it as a `commit: CfgCommit { … }`; the bar floats over the bottom
// of the page area while the current page's commit has something to show, and
// the page is given the bar's height as bottom padding. A window that hosts
// this Item — Nexus, or a standalone settings app built from the same pages —
// gets the bar, its keys (Ctrl+Enter, Ctrl+S) and the padding with it.
// ─────────────────────────────────────────────────────────────────────────────
Item {
    id: host

    // The host window's own sizes (P1-040) — Nexus passes its screen's set.
    property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }

    property string page: PageRegistry.pages.length > 0 ? PageRegistry.pages[0].id : ""
    // True while a person can see the pages: gates the refcounted telemetry
    // (a page's onScreen), so a poller started here stops when the window goes.
    property bool live: true
    // 0..1, how far the host window has brought its content in (Nexus: the
    // lifecycle's content fade). The navigation and the title arrive first,
    // the page a beat after, so what arrives reads as an order rather than
    // one flash; leaving, the page goes first and is gone by the time the
    // fade is two thirds done. 1 when nothing drives it.
    property real reveal: 1
    function _part(a, b) {
        if (SettingsLook.on) return 1   // the window brings everything at once
        const t = Math.max(0, Math.min(1, (host.reveal - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }

    // The apply bar, for a window that wants to know whether a draft is
    // showing (and for the suites, which measure it).
    readonly property alias applyBar: applyBar

    signal pageSelected(string id)
    signal closeRequested()

    // For the window around it, in the new look: what a press on the header or
    // on the empty part of the sidebar may drag, and the search's own Escape.
    readonly property Item dragHeader: pane
    readonly property real dragHeaderHeight: header.height
    function goBack() { return lookNav.item ? lookNav.item.goBack() : false }
    // Gives the keys to the sidebar, where opening the window puts them.
    function focusNav() { if (lookNav.item) lookNav.item.takeFocus() }

    // Pages move in the direction of the nav order (Phase 7): they bind to
    // `shownPage`, set only after `pageDir` is.
    property int    pageDir: 1
    property int    _pageIdx: 0
    property string shownPage: host.page
    function _indexOf(id) {
        const list = PageRegistry.hostPages
        for (let i = 0; i < list.length; i++) if (list[i].id === id) return i
        return 0
    }
    // The place in the list the person sees; the Repeater's own order is
    // _indexOf's.
    function _orderOf(id) {
        const list = PageRegistry.pages
        for (let i = 0; i < list.length; i++) if (list[i].id === id) return i
        return 0
    }
    onPageChanged: {
        const i = host._orderOf(host.page)
        arrival.restart()
        host.pageDir = i >= host._pageIdx ? 1 : -1
        host._pageIdx = i
        host.shownPage = host.page
    }
    Component.onCompleted: { host._pageIdx = host._orderOf(host.page); arrival.restart() }

    // A page and the window take this long to come in; see SettingsLook.settled.
    onLiveChanged: if (host.live) arrival.restart()
    Timer {
        id: arrival
        interval: Math.max(1, SettingsLook.openMove)
        onRunningChanged: SettingsLook.settled = !running
    }

    // The page item built for `id`, or null when it has not been visited yet
    // (pages are built on first visit). Rime Settings' IPC test hook calls a
    // page's own handler through this.
    function pageItem(id) {
        for (let i = 0; i < pagesRep.count; i++) {
            const l = pagesRep.itemAt(i)
            if (l && l.modelData && l.modelData.id === id)
                return l.item
        }
        return null
    }

    // ── A control asked for by name (NexusState.jumpTo) ─────────────
    // The settings list's search opens a page at the control it found. The
    // page may not be built yet (pages are built on first visit), so its
    // onLoaded below asks again.
    function _jump() {
        if (NexusState.jumpPage === "" || NexusState.jumpPage !== host.page) return
        const it = host.pageItem(NexusState.jumpPage)
        if (!it) return
        if (typeof it.jumpTo === "function") it.jumpTo(NexusState.jumpControl)
        NexusState.jumpPage = ""
    }
    Connections {
        target: NexusState
        function onJumpSerialChanged() { Qt.callLater(host._jump) }
    }

    // ── Left: navigation ────────────────────────────────────────────
    NavPane {
        id: nav
        visible: !SettingsLook.on
        enabled: visible
        anchors {
            left: parent.left
            top: parent.top
            bottom: parent.bottom
        }
        currentPage: host.page
        opacity: host._part(0.05, 0.65)
        onPageSelected: function (id) { host.pageSelected(id) }
    }

    Loader {
        id: lookNav
        active: SettingsLook.on
        anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
        width: SettingsLook.on ? Math.min(host.theme.px(246), host.width * 0.34) : 0
        sourceComponent: LookNav {
            theme: host.theme
            currentPage: host.page
            still: !host.live
            onPageSelected: function (id) { host.pageSelected(id) }
            onEnterPage: {
                const it = pane.currentPage
                const c = it && typeof it.firstControl === "function" ? it.firstControl(null) : null
                if (c) c.forceActiveFocus(Qt.TabFocusReason)
            }
        }
    }
    Shortcut {
        sequences: [StandardKey.Find]
        enabled: host.live && SettingsLook.on
        onActivated: if (lookNav.item) lookNav.item.focusSearch()
    }

    Rectangle {
        visible: !SettingsLook.on
        anchors {
            left: nav.right
            top: parent.top
            bottom: parent.bottom
            topMargin: theme.px(10)
            bottomMargin: theme.px(10)
        }
        width: 1
        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.07)
        opacity: host._part(0.05, 0.65)   // with the navigation it divides
    }

    // ── Right: header + page ────────────────────────────────────────
    Item {
        id: pane

        clip: SettingsLook.on
        anchors {
            left: SettingsLook.on ? lookNav.right : nav.right
            right: parent.right
            top: parent.top
            bottom: parent.bottom
            leftMargin: SettingsLook.on ? 0 : theme.px(1)
        }

        readonly property var current: PageRegistry.pageFor(host.page)

        Item {
            id: header
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
            }
            height: theme.px(SettingsLook.on ? 70 : 58)
            z: SettingsLook.on ? 3 : 0
            opacity: host._part(0.05, 0.65)

            Text {
                id: title
                anchors {
                    left: parent.left
                    leftMargin: theme.px(18)
                    top: parent.top
                    topMargin: theme.px(12)
                }
                visible: !SettingsLook.on   // there each page brings its own
                text: pane.current ? pane.current.title : ""
                color: Theme.textPrimary
                font.pixelSize: theme.typePageTitle
                font.weight: Font.DemiBold
            }

            Text {
                visible: !SettingsLook.on
                anchors {
                    left: parent.left
                    leftMargin: theme.px(18)
                    top: title.bottom
                    topMargin: theme.px(2)
                    right: devSwitch.item ? devSwitch.left : closeBtn.left
                    rightMargin: theme.px(8)
                }
                text: pane.current ? pane.current.subtitle : ""
                color: Theme.textSecondary
                font.pixelSize: theme.typeCaption
                elide: Text.ElideRight
            }

            // The sidebar lists the two pairing pages as one, Devices;
            // each says where the other is.
            Loader {
                id: devSwitch
                active: !SettingsLook.on && !PageRegistry.appMode
                        && (host.page === "remote-devices" || host.page === "remote-pair")
                anchors { right: closeBtn.left; rightMargin: theme.px(8); verticalCenter: closeBtn.verticalCenter }
                sourceComponent: RimePressable {
                    id: devLink
                    objectName: "devicesSwitch"
                    readonly property bool toPair: host.page === "remote-devices"
                    width: devText.implicitWidth + 2 * theme.px(12)
                    height: closeBtn.height
                    radius: height / 2
                    Accessible.name: devLink.toPair ? "Pair a device" : "Paired devices"
                    onActivated: host.pageSelected(devLink.toPair ? "remote-pair" : "remote-devices")
                    Rectangle { anchors.fill: parent; radius: parent.radius; color: devLink.tint(Theme.surfaceOverlay) }
                    Text {
                        id: devText
                        anchors.centerIn: parent
                        text: devLink.toPair ? "Pair a device  󰅂" : "󰅁  Paired devices"
                        font.pixelSize: theme.typeCaption; font.weight: Font.Medium
                        color: Theme.textSecondary
                    }
                    RimeFocusRing { target: devLink }
                }
            }

            CfgButton {
                visible: SettingsLook.on
                anchors { right: parent.right; rightMargin: theme.px(18); top: parent.top; topMargin: theme.px(18) }
                height: theme.px(34); width: height
                ghost: true
                art: "x"
                hint: "Close Settings"
                onClicked: host.closeRequested()
            }
            RimeIconButton {
                id: closeBtn
                visible: !SettingsLook.on
                anchors {
                    right: parent.right
                    rightMargin: theme.px(12)
                    top: parent.top
                    topMargin: theme.px(12)
                }
                glyph: "󰅖"
                label: "Close settings"
                radius: height / 2
                onActivated: host.closeRequested()
            }
        }

        // One LazyPage per registered page: built on first visit, kept
        // afterwards so scroll position and sub-page state survive
        // switching away and back. The stagger is on this wrapper: each
        // LazyPage owns its own opacity for page switches.
        Item {
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                bottom: parent.bottom
            }
            opacity: host._part(0.35, 1)

            Repeater {
                id: pagesRep
                model: PageRegistry.hostPages

                delegate: LazyPage {
                    required property var modelData

                    anchors {
                        left: parent.left
                        right: parent.right
                        top: parent.top
                        bottom: parent.bottom
                        topMargin: header.height
                        leftMargin: SettingsLook.on ? 0 : theme.px(8)
                        rightMargin: SettingsLook.on ? 0 : theme.px(8)
                        bottomMargin: SettingsLook.on ? 0 : theme.px(8)
                    }

                    glides: SettingsLook.on
                    still:  !host.live
                    id: lazy
                    // The page's title moves with the page (the new look).
                    Loader {
                        active: SettingsLook.on && lazy.active
                        y: -header.height
                        width: parent.width - theme.px(64)
                        height: header.height
                        sourceComponent: LookHeader {
                            readonly property var said: PageRegistry.pageFor(lazy.modelData.id)
                            theme: host.theme
                            title: said ? said.title : ""
                            subtitle: said ? said.subtitle : ""
                            action: lazy.item && lazy.item.headerAction ? lazy.item.headerAction : null
                        }
                    }

                    shown: host.shownPage === modelData.id
                    direction: host.pageDir
                    sourceComponent: modelData.component

                    // Pages that consume refcounted telemetry need to know
                    // whether a user can actually see them; without this a
                    // poller started here would run until logout.
                    onLoaded: {
                        const p = item
                        if (!p) return
                        if (NexusState.jumpPage === modelData.id) Qt.callLater(host._jump)
                        if (modelData.needsScreen)
                            p.onScreen = Qt.binding(() => host.live
                                                          && host.page === modelData.id
                                                          && !LockState.locked)
                        // Room under the last control while the apply bar
                        // shows for this page's draft, so the bar never sits
                        // on it.
                        if (p.bottomInset !== undefined)
                            p.bottomInset = Qt.binding(() => p.commit && p.commit.shown
                                                             ? applyBar.reserve + (SettingsLook.on ? theme.px(20) : 0) : 0)
                    }
                }
            }
        }

        // ── The apply bar ───────────────────────────────────────────────
        // One, for whichever page is current, over the bottom of the same
        // area the pages fill. Clipped to that area, so it comes up from the
        // page's own bottom edge rather than from the window's frame.
        readonly property Item currentPage: {
            pagesRep.count   // re-read once the Repeater has built its pages
            const lp = pagesRep.itemAt(host._indexOf(host.page))
            return lp && lp.item ? lp.item : null
        }

        // What lies under the bar fades out instead of showing around it.
        Rectangle {
            visible: SettingsLook.on && opacity > 0
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: theme.px(120)
            bottomRightRadius: PageRegistry.appMode ? 0 : theme.px(20)
            opacity: applyBar.shown ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: SettingsLook.openInside } }
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.alpha(Theme.background, 0) }
                GradientStop { position: 0.62; color: Theme.background }
            }
        }

        Item {
            readonly property real side: theme.px(SettingsLook.on ? 24 : 8)
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                bottom: parent.bottom
                topMargin: header.height
                leftMargin: side
                rightMargin: side
                bottomMargin: theme.px(8)
            }
            clip: true
            opacity: host._part(0.35, 1)

            CfgApplyBar {
                id: applyBar
                anchors {
                    left: parent.left
                    right: parent.right
                    bottom: parent.bottom
                    leftMargin: theme.px(8)
                    rightMargin: theme.px(8)
                }
                height: implicitHeight
                theme: host.theme
                model: pane.currentPage && pane.currentPage.commit !== undefined
                       ? pane.currentPage.commit : null
                keysEnabled: host.live
            }
        }
    }
}
