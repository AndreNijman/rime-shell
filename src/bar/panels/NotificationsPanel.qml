import QtQuick
import Quickshell
import "../"
import "../../"
import "../../services"

// What came in and has not been dealt with: read it, answer it, use its
// buttons, put it away (its cross, Delete, or a push to the side), or all of
// it. The notifications are NotificationService's, as in the classic centre
// (services/notifications/NotificationList.qml).
BarPanel {
    id: root
    panelWidth: root.theme.notificationsWidth
    readonly property int count: NotificationService.count

    property real now: Date.now()
    Timer { interval: 30000; repeat: true; triggeredOnStart: true; running: root.shown && root.count > 0; onTriggered: root.now = Date.now() }
    onCountChanged: { root.now = Date.now(); if (root.count > 0 && !gone.running) root.held = -1 }

    // One wrapper per notification: closing one destroys it, and a list whose
    // value is a destroyed object drops the card on the spot instead of letting
    // it leave.
    readonly property var _store: ({ cache: ({}) })
    readonly property var entries: {
        const had = root._store.cache, next = {}, out = []
        for (const n of NotificationService.list) {
            if (!n) continue
            const w = had[n.id] && had[n.id].note === n ? had[n.id] : { note: n, id: n.id }
            next[n.id] = w; out.push(w)
        }
        root._store.cache = next
        return out
    }
    signal clearing(var order)
    function clearAll() {
        root.clearing(root.entries.map(w => w.id))
        root._linger(root.count)
        root.forceActiveFocus()
        NotificationService.dismissAll()
    }

    // The last ones are gone from the list at once, and leave the screen after
    // it: the view stays, as tall as it was, until they have.
    property real held: -1
    function _linger(n) {
        if (Motion.reduced) return
        root.held = view.height
        gone.interval = Math.min(210, 35 * (n - 1)) + Motion.fadeOut
        gone.restart()
    }
    Timer { id: gone; onTriggered: root.held = -1 }

    // ── Answering ────────────────────────────────────────────────────────────
    property var replyId: null           // whose field is open
    function openReply(id) {
        const w = root.entries.find(e => e.id === id)
        if (!w || !w.note || !w.note.hasInlineReply) return false
        root.replyId = id
        return true
    }
    function _asked() { if (Popups.notificationReplyId !== null) root.openReply(Popups.notificationReplyId) }
    Connections { target: Popups; function onNotificationReplyIdChanged() { root._asked() } }
    onOpened: root._asked()
    onShownChanged: if (!root.shown) { root.replyId = null; gone.stop(); root.held = -1 }

    // The card that follows one that goes, for the keyboard.
    function _after(id) {
        const all = root.entries, i = all.findIndex(e => e.id === id)
        const w = i + 1 < all.length ? all[i + 1] : i > 0 ? all[i - 1] : null
        if (w) for (let k = 0; k < list.count; k++) {
            const it = list.itemAtIndex(k)
            if (it && it.modelData && it.modelData.id === w.id) { it.focusIt(); return }
        }
        root.forceActiveFocus()
    }
    function dismiss(id) {
        const w = root.entries.find(e => e.id === id)
        if (!w || !w.note) return
        root._after(id)
        if (root.count === 1) root._linger(1)
        w.note.dismiss()
    }

    PanelHead {
        id: head
        width: root.contentWidth
        text: "Notifications"
        PanelButton {
            visible: root.count > 0
            anchors.verticalCenter: parent.verticalCenter
            text: "Clear all"; label: "Clear all notifications"
            onActivated: root.clearAll()
        }
        BarGlyphButton {
            icon: "moon"
            anchors.verticalCenter: parent.verticalCenter
            label: "Do not disturb"
            Accessible.checkable: true
            Accessible.checked: ShellState.dnd
            color: ShellState.dnd ? Theme.accentText : Theme.textSecondary
            onActivated: ShellState.dnd = !ShellState.dnd
        }
    }
    PanelNote {
        width: root.contentWidth; big: true
        visible: root.count === 0 && root.held < 0
        text: ShellState.dnd ? "Do not disturb is on" : "Nothing new"
        // After the last card it comes softly; with the panel it comes with the rest.
        onVisibleChanged: if (visible && root.clock >= 90) soften()
    }

    Item {
        id: view
        visible: root.count > 0 || root.held >= 0
        width: root.contentWidth
        readonly property real most: root.maxHeight - root.pad.top - root.pad.bottom - head.height - root.gap
        height: root.count === 0 && root.held >= 0 ? root.held : Math.min(list.contentHeight, view.most)
        clip: list.scrolls

        ListView {
            id: list
            readonly property bool scrolls: contentHeight > view.most + 1
            width: parent.width
            // Its full height always: a view lets go of a card the moment it is
            // outside, and sized to its cards that is before one has left.
            height: view.most
            model: ScriptModel { values: root.entries }
            spacing: root.gap
            boundsBehavior: Flickable.StopAtBounds
            interactive: list.scrolls
            keyNavigationEnabled: false
            currentIndex: -1     // or the view hands the focus to a card itself, past its ring
            cacheBuffer: 1200
            Accessible.role: Accessible.List
            Accessible.name: "Notifications"

            add: Transition {
                id: come
                ParallelAnimation {
                    NumberAnimation { target: come.ViewTransition.item; property: "x"; from: Motion.travel(root.theme.px(24)); to: 0; duration: Motion.notificationShift; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel }
                    NumberAnimation { target: come.ViewTransition.item; property: "opacity"; from: 0; to: 1; duration: Motion.fadeIn }
                }
            }
            remove: Transition {
                id: go
                SequentialAnimation {
                    PauseAnimation { duration: Motion.travel(1) > 0 && go.ViewTransition.item ? Math.min(210, 35 * go.ViewTransition.item.rank) : 0 }
                    ParallelAnimation {
                        NumberAnimation { target: go.ViewTransition.item; property: "x"; to: Motion.travel(root.theme.px(70)); duration: Motion.notificationShift; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.standardAccel }
                        NumberAnimation { target: go.ViewTransition.item; property: "opacity"; to: 0; duration: Motion.fadeOut }
                    }
                }
            }
            displaced: Transition {
                NumberAnimation { property: "y"; duration: Motion.notificationShift; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.standard }
                NumberAnimation { property: "x"; to: 0; duration: Motion.notificationShift }
                NumberAnimation { property: "opacity"; to: 1; duration: Motion.hover }
            }
            delegate: NotificationCard {
                width: list.width
                owner: root
                onReveal: list.positionViewAtIndex(index, ListView.Contain)
            }
        }
        Rectangle {
            visible: list.scrolls
            anchors.right: parent.right
            width: root.theme.px(3); radius: width / 2
            y: list.visibleArea.yPosition * view.height
            height: Math.max(root.theme.px(20), list.visibleArea.heightRatio * view.height)
            color: Theme.outlineStrong
        }
    }
}
