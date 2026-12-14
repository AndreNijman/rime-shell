import QtQuick
import QtTest

// ─────────────────────────────────────────────────────────────────────────────
// LockState.lock() with the arrival's picture (windows/LockCapture.qml),
// behaviourally. Driven by tests/run-lock-capture-test.sh against the REAL
// src/state/LockState.qml, staged as a plain component (its singleton pragma
// stripped) so every case gets a fresh one.
//
// A lock that waits is a lock that can be lost, so what is pinned here is
// the waiting: it is short, it always ends in a lock, it ends at once for a
// repeated request, and nothing that arrives late can change the lock.
// ─────────────────────────────────────────────────────────────────────────────
TestCase {
    id: tc
    name: "LockCapture"
    when: windowShown

    Component { id: stateC; LockStateUnderTest {} }
    function make(props) {
        var o = createTemporaryObject(stateC, tc, props || {})
        verify(o !== null)
        return o
    }
    // Records the capture requests a state emits.
    function requests(s) {
        var got = []
        s.captureRequested.connect(function (seq) { got.push(seq) })
        return got
    }

    function test_without_a_capture_a_lock_is_immediate() {
        var s = make()
        var got = requests(s)
        s.lock()
        compare(s.locked, true, "engaged in the same call")
        compare(got.length, 0, "and nobody was asked for a picture")
    }

    function test_a_fresh_lock_waits_for_its_picture_then_engages() {
        var s = make({ captureEnabled: true })
        var got = requests(s)
        s.lock()
        compare(s.locked, false, "not yet: the picture has to be taken before the lock engages")
        compare(s.capturing, true)
        compare(got.length, 1)
        s.captured(got[0], { "eDP-1": "file:///run/x.ppm" })
        compare(s.locked, true, "engaged the moment the picture is ready")
        compare(s.capturing, false)
        compare(s.captures["eDP-1"], "file:///run/x.ppm", "and the surfaces can find it")
    }

    function test_no_picture_in_time_locks_anyway() {
        var s = make({ captureEnabled: true })
        var got = requests(s)
        var t0 = Date.now()
        s.lock()
        tryCompare(s, "locked", true, 1000)
        var took = Date.now() - t0
        verify(took >= 100 && took <= 250, "the cap engaged it on its own, ~120 ms (" + took + " ms)")
        compare(Object.keys(s.captures).length, 0, "with no picture: the old arrival")
    }

    function test_a_late_picture_is_thrown_away() {
        var s = make({ captureEnabled: true })
        var got = requests(s)
        s.lock()
        tryCompare(s, "locked", true, 1000)
        s.captured(got[0], { "eDP-1": "file:///run/late.ppm" })
        compare(Object.keys(s.captures).length, 0, "a picture that missed the lock never appears on it")
        compare(s.locked, true)
    }

    function test_a_picture_for_an_older_request_is_ignored() {
        var s = make({ captureEnabled: true })
        var got = requests(s)
        s.lock()
        s.captured(got[0] - 1, { "eDP-1": "file:///run/old.ppm" })
        compare(s.locked, false, "still waiting for its own")
        compare(Object.keys(s.captures).length, 0)
        s.captured(got[0], {})
        compare(s.locked, true)
    }

    function test_a_second_request_is_never_made_to_wait() {
        // Idle locks, and a lid closes a moment later: before_sleep's lock
        // must not queue behind the first one's picture.
        var s = make({ captureEnabled: true })
        s.lock()
        compare(s.locked, false)
        s.lock()
        compare(s.locked, true, "the second request engaged at once")
        compare(s.capturing, false)
    }

    function test_a_lock_during_the_unlock_release_holds_at_once() {
        // The 2026-09-26 fix: a correct password releases the lock a beat
        // later; a lock asked for in that beat must cancel the release, not
        // wait for a picture (the screen is the lock, there is nothing to take).
        var s = make()
        s.lock()
        s.captureEnabled = true
        s.unlocking = true
        var got = requests(s)
        s.lock()
        compare(s.unlocking, false, "the release is cancelled")
        compare(s.locked, true)
        compare(s.capturing, false, "no picture taken of a locked screen")
        compare(got.length, 0)
    }

    // A lock during the release (the Enter-up wait) keeps the session locked
    // and the curtain raised for the next unlock.
    function test_a_lock_during_the_release_keeps_the_curtain() {
        var s = make()
        s.lock()
        s.unlocking = true
        s.lock()
        compare(s.locked, true)
        compare(s.unlocking, false)
        compare(s.curtain, true, "the curtain is still raised for the next unlock")
    }

    // The curtain draws the lock's look. A lock asked for while the last
    // unlock's exit is still playing (curtain raised and armed) must not have
    // it drawn until the compositor has engaged the new lock.
    function test_a_lock_during_the_exit_is_not_armed_until_engaged() {
        var s = make()
        s.lock()
        s.lockSecure = true
        compare(s.curtainArmed, true, "premise: armed once the compositor engaged the first lock")
        s.unlocking = true          // Lockscreen.release(), then its timer:
        s.unlocking = false
        s.locked = false
        s.lockSecure = false
        compare(s.curtain, true, "premise: the exit is still playing on the curtain")
        compare(s.curtainArmed, true, "premise: still armed from the first lock")
        s.lock()
        compare(s.locked, true)
        compare(s.curtainArmed, false, "not armed: the compositor has not engaged this lock")
        s.lockSecure = true
        compare(s.curtainArmed, true, "armed again once it has")
    }

    // A lock asked for after the release but before the compositor has
    // confirmed it (`lockSecure` still true): the confirmation that then
    // arrives is the LAST lock's. It must neither take down this lock's
    // curtain nor leave it armed before this lock is engaged (found by review:
    // the next unlock then had no exit and the desktop appeared at once).
    function test_a_late_release_of_the_last_lock_keeps_the_next_curtain() {
        var s = make()
        s.lock()
        s.lockSecure = true
        s.unlocking = true          // Lockscreen.release(), then its timer:
        s.unlocking = false
        s.locked = false
        compare(s.lockSecure, true, "premise: the compositor has not confirmed the release yet")
        s.lock()
        compare(s.locked, true)
        compare(s.curtainArmed, false, "not armed: the compositor has not engaged this lock")
        s.lockSecure = false        // the last lock's release, arriving late
        compare(s.curtain, true, "the curtain stays raised for this lock's unlock")
        s.lockSecure = true         // this lock engages
        compare(s.curtainArmed, true, "armed once this lock is engaged")
    }

    // The rule that late confirmation must not break: a lock the compositor
    // engaged and then ended on its own still takes the curtain down.
    function test_a_lock_the_compositor_ended_takes_the_curtain_down() {
        var s = make()
        s.lock()
        s.lockSecure = true
        s.lockSecure = false
        compare(s.locked, true, "premise: the shell still believes it locked")
        compare(s.curtain, false, "no curtain left over a live desktop")
    }

    // Every output plays the exit on its own clock (UnlockCurtain). The shared
    // curtain comes down when the last has finished, not the first (found by
    // review: the other outputs' exits were cut off).
    function test_the_curtain_waits_for_every_output() {
        var s = make()
        s.lock()
        s.lockSecure = true
        s.locked = false
        s.retraceBegan()            // two outputs
        s.retraceBegan()
        s.retraceEnded()
        compare(s.curtain, true, "one output still retracing: the curtain stays up")
        s.retraceEnded()
        compare(s.curtain, false, "the last output finished: the curtain comes down")
    }

    // An exit cut short by a new lock leaves no count behind for the next.
    function test_a_lock_mid_exit_starts_the_count_afresh() {
        var s = make()
        s.lock()
        s.lockSecure = true
        s.locked = false
        s.retraceBegan()
        s.retraceBegan()
        s.lock()                    // a lock during the exit
        compare(s.curtain, true)
        s.lockSecure = false
        s.lockSecure = true
        s.locked = false
        s.retraceBegan()
        s.retraceEnded()
        compare(s.curtain, false, "the new exit's one output ends it")
    }

    function test_every_lock_asks_afresh() {
        var s = make({ captureEnabled: true })
        var got = requests(s)
        s.lock()
        s.captured(got[0], { "eDP-1": "file:///run/a.ppm" })
        s.locked = false            // (the release, as Lockscreen does it)
        s.lock()
        compare(got.length, 2)
        verify(got[1] > got[0], "a new request number")
        compare(Object.keys(s.captures).length, 0, "the last lock's picture is gone")
    }
}
