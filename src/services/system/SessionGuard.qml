import QtQuick
import Rime.Guard
import "../../"

// The one file that names Rime.Guard (src/native/rime-guard-plugin.cpp), which
// keeps passwords, and everything behind the lock screen, off the accessibility
// bus. Loaded by GuardLoader, never imported: see there.
QtObject {
    id: root

    // Handlers, not a Binding: the old generation of a reloading Shell must not
    // put anything back as it goes.
    readonly property bool sealed: LockState.sealed !== false
    onSealedChanged: RimeGuard.closed = root.sealed
    Component.onCompleted: RimeGuard.closed = root.sealed

    readonly property Connections _surfaces: Connections {
        target: LockState
        function onSurfaceMade(item) { RimeGuard.admit(item) }
    }
}
