import Quickshell
import QtQuick
import "../"
import "../windows"

// One output's top bar: the classic one (windows/TopBar.qml) or the new one
// (BarWindow.qml), as SettingsService.barStyle says, changed while running.
// `bar` is the one that is up. The next is built before the last is dropped,
// so what reads it (the popups, the settings window) never finds nothing.
Scope {
    id: root
    required property var screen
    property bool _fresh: false
    readonly property var bar: root._fresh ? fresh.item || classic.item : classic.item || fresh.item

    function _pick() {
        const next = SettingsService.newBar ? fresh : classic
        const last = SettingsService.newBar ? classic : fresh
        next.active = true
        root._fresh = SettingsService.newBar
        last.active = false
    }
    Component.onCompleted: root._pick()
    Connections {
        target: SettingsService
        function onNewBarChanged() { root._pick() }
    }

    LazyLoader { id: classic; TopBar    { screen: root.screen } }
    LazyLoader { id: fresh;   BarWindow { screen: root.screen } }
}
