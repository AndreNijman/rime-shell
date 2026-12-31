import Quickshell
import QtQuick
import "../"
import "../services"

// One output's top bar: the classic one (TopBar.qml) or the new one
// (bar/BarWindow.qml), as SettingsService.barStyle says, changed while running.
// `bar` is the one that is up. The next is built before the last is dropped,
// so what reads it (the popups, the settings window) never finds nothing.
// The new one is named by file, and nothing else imports its folder: with
// Classic none of it is even read (tests/run-bar-style-test.sh).
Scope {
    id: root
    required property var screen
    property bool _fresh: false
    property var  _new: null
    readonly property var bar: root._fresh ? root._new || classic.item : classic.item || root._new

    function _pick() {
        const before = root._new
        if (SettingsService.newBar && !root._new) {
            const c = Qt.createComponent(Qt.resolvedUrl("../bar/BarWindow.qml"))
            root._new = c.status === Component.Ready ? c.createObject(root, { screen: root.screen, placed: true }) : null
            // Better the bar that works than none.
            if (!root._new) console.warn("Rime bar: the new top bar did not load, the classic one stays: " + c.errorString())
        }
        const fresh = SettingsService.newBar && root._new !== null
        if (!fresh) classic.active = true
        root._fresh = fresh
        if (fresh) classic.active = false
        else if (before) { root._new = null; before.destroy() }
    }
    Component.onCompleted: root._pick()
    Connections {
        target: SettingsService
        // The next bar's toast must not take the last bar's for a new one.
        function onNewBarChanged() { NotificationService.lastToast = null; root._pick() }
    }

    LazyLoader { id: classic; TopBar { screen: root.screen } }
}
