import QtQuick
import QtQuick.Controls
import "../../"

// Scroll container matching the Keybinds page — flick + thin 3px scrollbar.
// Drop a stack of CfgSection children inside; they lay out top-to-bottom.
//
// `lifecycle` is how a page says what touching a control on it does. It is
// PINNED above the flickable rather than dropped in as the first child, because
// a promise about the whole page that scrolls off the top of it is a promise
// the reader sees once (roadmap P0-023, criterion 1).
Item {
    id: root
    default property alias content: col.data

    // ── right-to-left (roadmap P2-004) ────────────────────────────────────────
    // RTL in this shell was recorded for nineteen rounds as "the image cannot
    // render it". Round 20 measured that and it is false: Arabic, Hebrew, Thai
    // and Devanagari all fall out of the hardcoded JetBrains Mono into
    // image-owned fonts that cover them. What was actually missing is LAYOUT —
    // zero `LayoutMirroring` and zero `layoutDirection` in the whole tree — so
    // a reader of those scripts got a row whose label sat on the wrong side of
    // the side they read from.
    //
    // The switch is the application's own direction, which Qt takes from the
    // locale. Measured rather than assumed, because the image installs
    // `glibc-langpack-en` only: `Qt.application.layoutDirection` is
    // RightToLeft under LANG=ar_EG.UTF-8 and he_IL.UTF-8 and LeftToRight with
    // LANG unset, because QLocale parses the locale NAME itself instead of
    // asking the C library for a catalogue it does not have.
    //
    // `childrenInherit`, because the row's own anchors are half of it: the
    // control it holds anchors itself inside the row's right-hand slot.
    //
    // What this does NOT reach is recorded by tests/run-rtl-test.sh rather than
    // implied here — mirroring acts on anchors and positioners and cannot touch
    // an explicit `x:`.
    LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
    LayoutMirroring.childrenInherit: true
    property int contentSpacing: SettingsLook.on ? 0 : 2

    // One of settings-semantics.js's STATES. Empty renders nothing, so a page
    // that has not declared one is visibly undeclared rather than quietly
    // claiming to be live.
    property alias lifecycle: banner.lifecycle

    // The page's own backend error, if its writes are failing. Shown in place
    // of the lifecycle blurb — see CfgLifecycle.
    property alias lifecycleError: banner.error

    // What this page holds that the machine has not seen, if it stages
    // anything (see CfgCommit). Declared here, drawn by the settings host's one
    // CfgApplyBar, which floats over the bottom of the page.
    property CfgCommit commit: null

    // Room under the last control for that bar, set by the host while the bar
    // is showing over this page: added to the scrollable height, so the last
    // control can be scrolled clear of the bar instead of under it.
    property real bottomInset: 0

    // ONE horizontal anchor plus an explicit width, not `x:` and not left+right.
    //
    // `x: 2` was the original, and it was the one thing in this file mirroring
    // could not reach: an explicit x is a number and stays a number, so the
    // banner kept a 2px inset on the LEFT and a 12px inset on the right in a
    // right-to-left layout — inside the very component that declares the
    // mirroring. `anchors.left` IS resolved by LayoutMirroring (it becomes the
    // right edge), so the inset follows the reading direction; the width stays
    // a single rule, which is what the old comment here was protecting.
    // tests/run-rtl-test.sh measures the banner's x in both directions.
    // On the content's left edge (12, where the rows' text starts) and out to
    // the scroll lane (4 from the right): asymmetric on purpose, so a mirrored
    // layout moves it and tests/run-rtl-test.sh can see that it did.
    CfgLifecycle {
        id: banner
        anchors.left:       root.left
        anchors.leftMargin: SettingsLook.on ? root._edge : 12
        y:     banner.visible ? 8 : 0
        width: SettingsLook.on ? col.width : root.width - 16
    }

    Flickable {
        id: flick
        anchors.top:         parent.top
        anchors.topMargin:   banner.visible ? banner.height + 12 : SettingsLook.on ? 0 : 6
        anchors.left:        parent.left
        anchors.right:       parent.right
        anchors.bottom:      parent.bottom
        // 4 in from the page, the column 8 further: the rows' hover layer
        // bleeds 8 past their text into that room, and the scrollbar keeps a
        // lane of its own at the right instead of running over the content.
        anchors.leftMargin:  4
        anchors.rightMargin: 4
        anchors.bottomMargin: SettingsLook.on ? 0 : 12
        contentWidth:  width
        contentHeight: SettingsLook.on ? col.y + col.implicitHeight + 10 + root.bottomInset
                                       : col.implicitHeight + 16 + root.bottomInset
        clip:          true
        boundsBehavior: Flickable.StopAtBounds

        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
            contentItem: Rectangle { visible: !SettingsLook.on || flick.contentHeight > flick.height + 1; implicitWidth: SettingsLook.on ? 5 : 3; implicitHeight: 40; radius: 1.5; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.22) }
            background: Item {}
        }

        Column {
            id: col
            anchors.left:       parent.left
            anchors.leftMargin: SettingsLook.on ? root._edge - 4 : 8
            y:       SettingsLook.on ? 10 : 0
            width:   SettingsLook.on ? flick.width - 2 * (root._edge - 4) : flick.width - 16
            spacing: root.contentSpacing
        }
    }

    // The new look's edge: the page title starts on it too (SettingsHost). The
    // top of the view fades into the window, so rows do not end in a hard cut
    // under the title.
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    readonly property real _edge: theme.px(31)
    Rectangle {
        visible: SettingsLook.on && flick.contentY > 0
        anchors { left: flick.left; right: flick.right; top: flick.top; rightMargin: 10 }
        height: root.theme.px(10)
        gradient: Gradient {
            GradientStop { position: 0; color: Theme.background }
            GradientStop { position: 1; color: Qt.rgba(Theme.background.r, Theme.background.g, Theme.background.b, 0) }
        }
    }

    // A jump in the new look glides there; it is a step with Reduce motion.
    NumberAnimation {
        id: glide
        target: flick; property: "contentY"
        duration: SettingsLook.pageMove
        easing.type: Easing.BezierSpline; easing.bezierCurve: SettingsLook.glide
    }
    function toTop() { glide.stop(); flick.contentY = 0 }

    // The first thing in `it` the keyboard can land on.
    function firstControl(it) {
        const from = it || col
        for (const c of from.children) {
            if (!c.visible || !c.enabled) continue
            if (c.activeFocusOnTab) return c
            const deeper = root.firstControl(c)
            if (deeper) return deeper
        }
        return null
    }

    // Tab onto a control below the fold scrolls it into view (UI/UX roadmap v3
    // Phase 21): the focus moved and the ring sat off-screen, so on a long page
    // the keyboard user saw nothing happen. Whatever holds the keys, if it is
    // on this page — 8 px clear of the edges, for the ring — and only by as
    // much as it takes; a control already in view does not move the page.
    readonly property Item _focused: root.Window.activeFocusItem
    on_FocusedChanged: {
        const it = root._focused
        if (!it || !root.visible) return
        let p = it
        while (p && p !== col) p = p.parent
        if (!p) return
        const y = it.mapToItem(col, 0, 0).y
        // The bottom of the view is the top of the apply bar while it shows:
        // a control scrolled "into view" underneath it is not in view.
        const view = flick.height - root.bottomInset
        const top = y - 8, bottom = y + it.height + 8
        if (top < flick.contentY)
            flick.contentY = Math.max(0, top)
        else if (bottom > flick.contentY + view)
            flick.contentY = Math.min(Math.max(0, flick.contentHeight - flick.height), bottom - view)
    }

    // Bring the section or row called `name` to the top of the view (the
    // settings list's search, through NexusState.jumpTo). Sections match by
    // title, rows by label, ignoring case; false when the page has neither.
    function jumpTo(name) {
        // "Mouse > Pointer speed" is that row in that section, where a page has
        // two rows of one name.
        const path = String(name || "").toLowerCase().split(" > ")
        let want = path[0]
        if (want === "") return false
        let hit = null
        const visit = function (it) {
            if (hit || !it || !it.visible) return
            if ((it.title !== undefined && String(it.title).toLowerCase() === want)
                    || (it.label !== undefined && typeof it.label === "string"
                        && it.label.toLowerCase() === want)) { hit = it; return }
            for (const c of it.children) visit(c)
        }
        visit(col)
        if (hit && path.length > 1) {
            const within = hit
            if (typeof within.openNow === "function") within.openNow()
            hit = null
            want = path[1]
            for (const c of within.children) visit(c)
        }
        if (!hit) return false
        // A page built a moment ago may not be laid out yet: the positioners
        // place their children at the next polish, and y would read 0.
        const settle = function (it) {
            for (const c of it.children) settle(c)
            if (typeof it.forceLayout === "function") it.forceLayout()
        }
        settle(col)
        const y = hit.mapToItem(col, 0, 0).y
        if (SettingsLook.on) {
            const to = Math.max(0, Math.min(Math.max(0, flick.contentHeight - flick.height), y - theme.px(180)))
            const c = root.firstControl(hit)
            if (c) c.forceActiveFocus(Qt.TabFocusReason)
            glide.stop()
            if (glide.duration > 0) { glide.to = to; glide.start() }
            else flick.contentY = to
            if (typeof hit.flash === "function") hit.flash()
            return true
        }
        flick.contentY = Math.max(0, Math.min(Math.max(0, flick.contentHeight - flick.height), y - 8))
        return true
    }
}
