pragma Singleton
import QtQuick

// ─────────────────────────────────────────────────────────────
// LockState — global session-lock flag.
//
// The single source of truth for whether the native lock screen is up.
//   • Set true  → WlSessionLock in windows/Lockscreen.qml engages the
//                 compositor session-lock and shows the lock surface.
//   • Set false → ONLY set by a successful PAM authentication inside
//                 Lockscreen.qml. Never flip this to false from IPC or any
//                 other path — that would be a trivial lock bypass.
//
// Written by:  IpcManager "lockscreen" handler (lock only), PowerMenu — both
//              through lock(), which may take up to 120 ms to engage while
//              windows/LockCapture.qml takes the arrival's first frame — and
//              services/system/LockKeeper.qml through resume() (lock only).
// Read by:     windows/Lockscreen.qml (WlSessionLock.locked binding).
// ─────────────────────────────────────────────────────────────

QtObject {
    id: root

    // True while the session is locked. Default false: a Shell comes up
    // locked only through resume(), when a Shell on this compositor held the
    // lock when it was reloaded, killed or restarted (LockKeeper).
    property bool locked: false

    // ── The unlock, as motion (2026-09-26; released at once since 2026-12) ──
    // Presentation only; neither of these unlocks anything. Both are set by
    // Lockscreen.qml's PAM-success path, which is still the one writer of
    // `locked = false`. It releases the lock as soon as the password is
    // accepted, or when the Enter that submitted it comes back up if it is
    // still held (at most 300 ms; see Lockscreen.release()).
    //   unlocking  auth passed; the release is waiting for that key-up
    //   curtain    the lock's own look, mapped over everything BEHIND the lock
    //              so that, when the lock lets go, the same picture is there
    //              and retraces the arrival over the live desktop, taking no
    //              input (windows/UnlockCurtain.qml). Raised as the lock
    //              engages — not at the unlock — so it has long had its first
    //              frame by the time it is needed; it comes down once every
    //              output's retrace has finished (retraceEnded).
    property bool unlocking: false
    property bool curtain: false
    // A new lock disarms the curtain until the compositor engages it. A lock
    // asked for while the last unlock's exit is still playing finds the curtain
    // raised and armed from that lock; left armed, it would draw the lock's look
    // (password card included) over a desktop that is not locked yet, and keep
    // it there, taking no input, if this lock never engaged. Always, even with
    // `lockSecure` still true: then that is the LAST lock's, whose release the
    // compositor has not confirmed yet (found by review), not this one's.
    onLockedChanged: if (root.locked) {
        root.unlocking = false
        root.curtain = true
        root._engaged = false
        root._retraces = 0
        root.curtainArmed = false
    }

    // The curtain may only cover the desktop once the compositor has actually
    // engaged the lock (Lockscreen mirrors ext-session-lock's `secure` here):
    // a lock that failed to engage must leave the desktop visible and usable,
    // not hidden behind a wallpaper. Armed once per lock and kept through the
    // release, so the fade does not depend on the order `locked` and `secure`
    // come down in.
    property bool lockSecure: false
    property bool curtainArmed: false
    // The compositor has engaged THIS lock (`lockSecure` came up while it was
    // asked for). A `lockSecure = false` before that is the previous lock's
    // release arriving late, and says nothing about this one.
    property bool _engaged: false
    onLockSecureChanged: {
        if (root.lockSecure && root.locked) root._engaged = true
        if (root.lockSecure && root.curtain) root.curtainArmed = true
        // The compositor ended a lock it had engaged (ext-session-lock lets it)
        // while the shell still believes it locked: the curtain must not stay
        // over a live desktop with nothing to take it down.
        if (!root.lockSecure && root.locked && !root.unlocking && root._engaged) root.curtain = false
    }
    onCurtainChanged: if (!root.curtain) root.curtainArmed = false

    // The exit plays on every output at once, each on its own clock
    // (UnlockCurtain): one output's first frame after the release can come
    // well after another's. The curtain is shared, so it comes down only when
    // the last output has finished; the first one to finish used to take it
    // down for all of them (found by review).
    property int _retraces: 0
    function retraceBegan() { root._retraces += 1 }
    function retraceEnded() {
        root._retraces = Math.max(0, root._retraces - 1)
        if (root._retraces === 0 && !root.locked) root.curtain = false
    }

    // ── What the rest of the Shell may do meanwhile ─────────────────────────
    // True from the moment a lock is asked for until it is over in every
    // respect: `locked` alone goes false before the compositor has let go, and
    // is still false while a lock is waiting for its picture. A value that
    // cannot be read counts as locked. While it is true nothing outside the
    // lock screen is published to other programs (services/system/
    // SessionGuard.qml), and nothing opens or runs on another program's word:
    // the IPC verbs (IpcManager), and the actions themselves.
    readonly property bool sealed: root.locked !== false || root.capturing !== false
                                   || root.unlocking !== false || root.lockSecure !== false
    // The content item of a lock surface, as soon as there is one.
    signal surfaceMade(var item)

    // ── The ONE way to ask for a lock ───────────────────────────────────────
    // Every lock request (IPC — hypridle's lock_cmd, before_sleep and idle —
    // and the power menu) comes through here, not by writing `locked`. A
    // correct password may release the lock a beat later (while the Enter
    // that submitted it is still held), and during that beat `locked` is
    // still true: a bare `locked = true` changed nothing and was LOST, and the
    // release timer then unlocked anyway — so a lid closed just after Enter
    // would suspend and resume UNLOCKED (found by review, 2026-09-26).
    // Cancelling the release is what makes a lock asked for in that window
    // hold.
    //
    // It no longer engages in the same instant (2026-09-27): the lock screen's
    // first frame is the desktop as it was, which then recedes into the lock
    // (Andre: "make the transition to lock screen actually cleaner and sleek
    // not just fading"), and that picture has to be taken BEFORE the lock
    // engages — once it has, the compositor shows nothing but the lock. So a
    // fresh lock asks windows/LockCapture.qml for it and engages when it is
    // ready, or when _captureCap runs out (120 ms; a capture takes 16-31 ms on
    // the L16), whichever is first. Nothing waits on the capture beyond that:
    // with no capture the lock arrives the way it did before.
    //
    // At once, with no capture: a lock asked for while locked — the release
    // window included, which is what makes it hold — or while a capture is
    // already running (a second request is never made to wait), or when there
    // is nothing to capture with (LockCapture absent, no grim, Reduce Motion).
    function lock() {
        root.unlocking = false
        root.lockStarting()
        if (root.locked || root.capturing || !root.captureEnabled) { root._engage(); return }
        root.capturing = true
        root.captures = ({})
        root.captureSeq += 1
        root._captureCap.restart()
        root.captureRequested(root.captureSeq)
    }

    // ── Taking a lock back after a reload or a restart ──────────────────────
    // services/system/LockKeeper.qml calls this when this Shell starts (a
    // fresh process, or a new generation after a configuration reload) on a
    // record saying the session was locked by a Shell on this compositor.
    // It engages AT ONCE, never through the capture: a new generation has to
    // want the lock before Quickshell hands it the old generation's lock, and
    // a wait for a picture would let it take that lock over and release it
    // (measured on Quickshell 0.3.2; see LockKeeper's header). Otherwise
    // exactly lock(): it cancels a release and says lockStarting first.
    function resume() {
        root.unlocking = false
        root.lockStarting()
        root._engage()
    }

    // Emitted by lock() before it captures or engages anything: whoever must
    // know about a lock before the compositor is asked for it connects here.
    // services/system/LockFileService.qml writes rime-remoted's lock file in
    // its handler, synchronously, so the file says locked before the lock
    // surface can have focus (a phone used as a touchpad stops there). A
    // signal rather than a call so this file imports nothing: the lock-capture
    // suite runs it on its own.
    signal lockStarting()

    // ── The desktop as it was, for the arrival ──────────────────────────────
    // Presentation only, like `unlocking` and `curtain`: none of this can hold
    // the session unlocked past _captureCap, and none of it unlocks anything.
    //   captureEnabled  LockCapture exists and can take the picture
    //   capturing       a lock is waiting (at most _captureCap) for it
    //   captures        screen name → image URL, for THIS lock only; published
    //                   by captured(), read once by each lock surface as it
    //                   arrives, emptied by the next lock
    property bool captureEnabled: false
    property bool capturing: false
    property var captures: ({})
    property int captureSeq: 0
    signal captureRequested(int seq)

    // LockCapture: every output's picture for request `seq` is ready (or has
    // failed; a screen missing from `shots` arrives without one). Ignored once
    // the lock has engaged without them: a late picture never appears mid-way.
    function captured(seq, shots) {
        if (seq !== root.captureSeq || !root.capturing) return
        root.captures = shots
        root._engage()
    }

    function _engage() {
        root.capturing = false
        root._captureCap.stop()
        root.locked = true
    }
    property Timer _captureCap: Timer {
        interval: 120
        repeat: false
        onTriggered: root._engage()
    }
}
