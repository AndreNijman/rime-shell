pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// ─────────────────────────────────────────────────────────────────────────────
// IdleDimService — the idle dim of the laptop panel, and the wake-up after it.
//
// hypridle decides WHEN the session is idle: it is the only thing that sees
// logind, org.freedesktop.ScreenSaver and Wayland inhibitors. Its listeners call
// `qs ipc call idle dim | screenOff | wake` (src/config/hypridle.conf,
// IpcManager's `idle` target), and this service does the rest.
//
// Why the Shell owns the wake-up. hypridle 0.1.8 recreates every listener's
// idle notification when its inhibitor count drops to 0 while the session is
// idle (an app taking and releasing a ScreenSaver inhibit is enough). A listener
// whose on-timeout already ran then never gets "resumed", so its on-resume never
// runs: the panel stayed at 10% after the person came back, and the display-off
// listener's `DpmsControl.sh on` was lost the same way. Worse, a second
// on-timeout made `brightnessctl -s` save 10% as the level to go back to.
// Measured on a headless labwc (tests/run-idle-dim-test.sh): idle, inhibit taken
// and released, then input, ran the dim and never the restore.
//
// So once dim() or screenOff() has run, this service watches for the person's
// return itself, through its own ext-idle-notify watcher:
//   * an IdleMonitor with a 1 s timeout that ignores inhibitors (a playing
//     video is not a person). The person is already idle, so it reports idle
//     about 1 s after it is armed; its first change back to not idle is input,
//     and calls wake().
//   * input in the first moments after arming does not show as "not idle": the
//     monitor simply reports idle 1 s after that input instead (measured on
//     labwc; enabling the monitor always starts it at not idle, so it inherits
//     no idle state). So if it has not reported idle 1.5 s after arming, there
//     was input, and that also calls wake(). The worst case is input in the
//     first half second after arming and then none: the monitor reports idle
//     before the 1.5 s check, the watcher stays armed, and the NEXT input
//     wakes the panel (tests/run-idle-dim-test.sh case f measures it). In that
//     window hypridle's own on-resume, when it works, wakes it at once.
// hypridle's on-resume still calls wake() too; wake() is idempotent.
// Nothing runs while nothing is armed: the monitor is disabled and the timer
// stopped.
//
// The record. $XDG_RUNTIME_DIR/rime-shell/idle-dim.json holds the level to go
// back to (and its panel) and whether the display was turned off, so a Shell
// that is reloaded or restarted in the middle puts the level back when it
// starts, and watches for input to turn the display back on. Ordered so that
// a crash at any point leaves a way back:
//   * the record is on disk BEFORE the panel is lowered;
//   * it is removed only AFTER brightnessctl has reported the restore written
//     (BrightnessService.writeDone), and the display part only after
//     `DpmsControl.sh on` exited 0;
//   * a record whose panel discovery has not found (yet) is kept; one for a
//     different panel than the one now present is dropped.
// A failed restore keeps the record and the level for the next wake or start.
// A failed `DpmsControl.sh on` keeps the display recorded as off and re-arms
// the watcher, so the next input tries again, up to three times per display-off.
//
// The writes go through BrightnessService.setRaw, which marks them as the
// Shell's own, so the brightness OSD does not show for them. Only the internal
// panel is dimmed: with no backlight device (a desktop) dim() and the restore
// do nothing to brightness, and screenOff()/wake() still work.
// ─────────────────────────────────────────────────────────────────────────────
Singleton {
    id: root

    // dim() has run and wake() has not (whether or not the level was lowered:
    // a panel already at or below the dim level is left alone).
    property bool dimmed: false
    // The display was turned off for idle and has not been confirmed back on.
    property bool screenIsOff: false

    // Off, and nobody has come back yet.
    readonly property bool keepsDark: root.screenIsOff && root._armed

    readonly property string idleState: root.screenIsOff ? "off" : (root.dimmed ? "dimmed" : "awake")

    // The dim level, as a fraction of the panel's maximum.
    readonly property real dimFraction: 0.10

    // The raw level to go back to and the panel it belongs to; -1 when there is
    // nothing to restore. Kept until a write of it is confirmed.
    property int _savedRaw: -1
    property string _savedDevice: ""
    property bool _dimApplied: false
    // A dim level waiting for the record that makes it recoverable, and the
    // record request it waits for.
    property int _dimWanted: -1
    property int _dimSeq: 0
    // Levels written and not yet reported by BrightnessService.writeDone.
    property int _dimWrite: -1
    property int _restoring: -1

    // `DpmsControl.sh on` attempts since the display went off.
    property int _dpmsTries: 0
    readonly property int _dpmsMaxTries: 3

    // The wake watcher (header). `_armed` is cleared BEFORE the monitor is
    // disabled: disabling it reports isIdle false (measured, Quickshell 0.3.2),
    // which must not count as the person coming back.
    property bool _armed: false
    property bool _sawIdle: false

    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || ""
    readonly property string dir: root.runtimeDir === "" ? "" : root.runtimeDir + "/rime-shell"
    readonly property string path: root.dir === "" ? "" : root.dir + "/idle-dim.json"

    // ── The calls hypridle makes ────────────────────────────────────────────
    function dim() {
        root._arm()
        if (root.dimmed)
            return       // a second on-timeout: keep the level saved the first time
        root.dimmed = true
        root._dimApplied = false
        root._restoring = -1             // an earlier restore no longer matters
        root._applyDim()
    }

    function screenOff() {
        if (!root.screenIsOff) {
            root.screenIsOff = true
            root._dpmsTries = 0
            root._persist()
        }
        root._arm()
    }

    function wake() {
        root._disarm()
        root.dimmed = false
        root._dimApplied = false
        root._dimWanted = -1
        // A restore write that a newer write replaced never reports (it is
        // killed): never let it block this one.
        root._restoring = -1
        root._restore()
        if (root.screenIsOff)
            root._turnOn()
    }

    // ── The dim ─────────────────────────────────────────────────────────────
    function _dimLevel() {
        return Math.max(2, Math.round(BrightnessService.max * root.dimFraction))
    }

    // Waits for BrightnessService's start-up lookup; runs once per dim.
    function _applyDim() {
        if (!root.dimmed || root._dimApplied || !BrightnessService.discovered)
            return
        root._dimApplied = true
        if (BrightnessService.max <= 0)
            return       // no internal panel: nothing to dim
        const level = root._dimLevel()
        if (root._savedRaw >= 0 && root._savedDevice !== BrightnessService.device) {
            root._savedRaw = -1          // a record for another panel
            root._savedDevice = ""
        }
        if (root._savedRaw < 0) {
            if (BrightnessService.raw <= level)
                return   // never raise the panel; nothing to restore
            root._savedRaw = BrightnessService.raw
            root._savedDevice = BrightnessService.device
        }
        if (BrightnessService.raw <= level) {
            root._persist()
            return
        }
        // The record first, then the panel (header).
        root._dimWanted = level
        root._dimSeq = root._persist()
        if (root._dimSeq < 0)
            root._writeDim()             // no runtime dir: nothing to wait for
    }

    function _writeDim() {
        const level = root._dimWanted
        root._dimWanted = -1
        if (!root.dimmed || level < 0)
            return
        root._dimWrite = level
        BrightnessService.setRaw(level)
    }

    // ── The restore ─────────────────────────────────────────────────────────
    function _restore() {
        if (root.dimmed || root._savedRaw < 0 || root._restoring >= 0)
            return
        if (!BrightnessService.discovered || BrightnessService.max <= 0)
            return       // no panel found (yet): keep the record
        if (BrightnessService.device !== root._savedDevice || root._savedRaw > BrightnessService.max) {
            root._forget()               // the record is for another panel
            return
        }
        if (BrightnessService.raw === root._savedRaw && !BrightnessService.writing) {
            root._forget()
            return
        }
        root._restoring = root._savedRaw
        BrightnessService.setRaw(root._savedRaw)
    }

    function _forget() {
        root._savedRaw = -1
        root._savedDevice = ""
        root._persist()
    }

    readonly property Connections _backlight: Connections {
        target: BrightnessService
        function onDiscoveredChanged() { root._onBacklight() }
        function onMaxChanged() { root._onBacklight() }
        function onDeviceChanged() { root._onBacklight() }
        function onWriteDone(value, ok) {
            if (value === root._restoring) {
                root._restoring = -1
                if (!ok)
                    console.warn("IdleDimService: could not restore the brightness to " + value
                                 + "; it is kept for the next wake or Shell start")
                else if (!root.dimmed)
                    root._forget()
            } else if (value === root._dimWrite) {
                root._dimWrite = -1
                if (!ok && root.dimmed) {
                    // The panel was not lowered: there is nothing to restore.
                    console.warn("IdleDimService: could not dim the panel to " + value)
                    root._forget()
                }
            }
        }
    }

    function _onBacklight() {
        root._restore()
        root._applyDim()
    }

    // ── The display ─────────────────────────────────────────────────────────
    function _turnOn() {
        if (root._dpmsOn.running)
            return
        root._dpmsTries++
        root._dpmsOn.running = true
    }

    readonly property Process _dpmsOn: Process {
        command: ["bash", Quickshell.shellDir + "/src/scripts/DpmsControl.sh", "on"]
        running: false
        stderr: SplitParser {
            onRead: data => console.warn("IdleDimService: " + data)
        }
        onExited: function (exitCode, exitStatus) {
            if (exitCode === 0) {
                root.screenIsOff = false
                root._dpmsTries = 0
                root._persist()
                return
            }
            if (root._dpmsTries === 1)
                console.warn("IdleDimService: DpmsControl.sh on failed (exit " + exitCode
                             + "); the next input tries again, at most "
                             + root._dpmsMaxTries + " times")
            if (root._dpmsTries < root._dpmsMaxTries)
                root._arm()
        }
    }

    // ── The wake watcher ────────────────────────────────────────────────────
    function _arm() {
        if (root._armed)
            return
        root._sawIdle = false
        root._armed = true
        root._deadline.restart()
    }

    function _disarm() {
        root._armed = false
        root._sawIdle = false
        root._deadline.stop()
    }

    readonly property IdleMonitor _monitor: IdleMonitor {
        enabled: root._armed
        timeout: 1
        respectInhibitors: false
        onIsIdleChanged: {
            if (!root._armed)
                return
            if (isIdle)
                root._sawIdle = true
            else if (root._sawIdle)
                root.wake()
        }
    }

    // How long the monitor has to say it is idle, ms. On a busy machine it can
    // be late, and then the display came back on with nobody there. A phone
    // waits longer (shell-mobile.qml): it is woken by its power key at once, and
    // a touch in the first second after that key is more likely a pocket.
    property int patience: 1500
    readonly property Timer _deadline: Timer {
        interval: root.patience
        repeat: false
        onTriggered: {
            if (root._armed && !root._sawIdle)
                root.wake()
        }
    }

    // ── The record on disk ──────────────────────────────────────────────────
    // One writer process at a time; a change while it runs runs it again with
    // the newest state. Returns the request's number (-1: no runtime dir), so
    // the dim can wait until a run that includes its level has finished.
    property int _seqWanted: 0
    property int _seqRun: 0
    property bool _persistAgain: false

    function _persist() {
        if (root.path === "")
            return -1
        root._seqWanted++
        if (root._persistProc.running)
            root._persistAgain = true
        else
            root._runPersist()
        return root._seqWanted
    }

    function _runPersist() {
        root._seqRun = root._seqWanted
        const keep = root._savedRaw >= 0 || root.screenIsOff
        const text = keep ? JSON.stringify({
            "device": root._savedDevice,
            "raw": root._savedRaw,
            "off": root.screenIsOff
        }) : ""
        root._persistProc.command = ["sh", "-c",
            "umask 077; d=$1; f=$2; " +
            "if [ -z \"$3\" ]; then rm -f -- \"$f\"; exit 0; fi; " +
            "mkdir -p -- \"$d\" && t=\"$d/.idle-dim.json.$$\" && " +
            "printf '%s\\n' \"$3\" > \"$t\" && mv -f -- \"$t\" \"$f\"",
            "sh", root.dir, root.path, text]
        root._persistProc.running = true
    }

    readonly property Process _persistProc: Process {
        running: false
        onExited: function (exitCode, exitStatus) {
            if (exitCode !== 0)
                console.warn("IdleDimService: could not update " + root.path + " (exit " + exitCode + ")")
            // A dim waiting for its record goes ahead even if the write failed:
            // the level is still kept in memory for this Shell's wake.
            if (root._dimWanted >= 0 && root._seqRun >= root._dimSeq)
                root._writeDim()
            if (root._persistAgain) {
                root._persistAgain = false
                root._runPersist()
            }
        }
    }

    // What a previous Shell left: read once, at start.
    readonly property FileView _startFile: FileView {
        path: root.path
        blockLoading: true
        blockAllReads: true
        watchChanges: false
        printErrors: false
    }

    Component.onCompleted: {
        if (root.path === "")
            return
        const text = String(root._startFile.text() || "").trim()
        if (text === "")
            return
        let usable = false
        try {
            const v = JSON.parse(text)
            if (v !== null && typeof v === "object") {
                if (Number.isInteger(v.raw) && v.raw > 0) {
                    root._savedRaw = v.raw
                    root._savedDevice = String(v.device || "")
                    usable = true
                }
                if (v.off === true) {
                    root.screenIsOff = true
                    root._dpmsTries = 0
                    root._arm()
                    usable = true
                }
            }
        } catch (e) {
        }
        if (!usable)
            root._persist()      // unreadable: drop it
        else
            root._restore()
    }
}
