import Quickshell
import QtQuick
import "./src/services"
import "./src/state"
import "./src/windows"

// How soon a correct password gives the desktop back. Run through
// tests/run-unlock-release-test.sh, which stages this at the root of a COPY of
// the tree whose Lockscreen authenticates against a private PAM directory
// (pam_permit, or pam_deny for the wrong-password case: nobody's account is
// ever asked), hosts it on a headless labwc, and types at it with a virtual
// keyboard beside an out-of-process probe window.
//
// This file locks once, then prints the instants the runner judges:
//   "UR <ms> mark locked"         the compositor acknowledged the lock
//   "UR <ms> unlocking <bool>"    true: PAM said yes (Lockscreen.release())
//   "UR <ms> enterHeld <bool>"    the lock saw the submitting Enter go down/up
//   "UR <ms> locked <bool>"       false: the release (LockState.locked)
//   "UR <ms> secure <bool>"       false: the compositor let the lock go
//   "UR <ms> curtain <bool>"      false: the unlock's retrace has finished
//   "UR <ms> done"
// $UR_LINGER: ms to stay up after the lock (the runner types meanwhile).
ShellRoot {
    id: t
    function say(s) { console.warn("UR " + Date.now() + " " + s) }

    Lockscreen { id: lock }
    UnlockCurtain {}

    property bool everSecure: false
    Connections {
        target: lock
        function onSecureStateChanged() {
            t.say("secure " + lock.secure)
            if (lock.secure && !t.everSecure) { t.everSecure = true; t.say("mark locked") }
        }
        function onEnterHeldChanged() { t.say("enterHeld " + lock.enterHeld) }
        ignoreUnknownSignals: true
    }
    Connections {
        target: LockState
        function onUnlockingChanged() { t.say("unlocking " + LockState.unlocking) }
        function onLockedChanged() { t.say("locked " + LockState.locked) }
        function onCurtainChanged() { t.say("curtain " + LockState.curtain) }
    }

    Timer {
        interval: 1500
        running: true
        onTriggered: { t.say("mark lock"); LockState.lock() }
    }
    Timer {
        interval: Number(Quickshell.env("UR_LINGER") || "9000")
        running: true
        onTriggered: { t.say("done"); Qt.exit(0) }
    }
    Component.onCompleted: t.say("pid " + Quickshell.processId)
}
