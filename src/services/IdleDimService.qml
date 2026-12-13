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
//     labwc). So if it has not reported idle 1.5 s after arming, there was
//     input, and that also calls wake(). A key pressed in the first half second
//     can still go unseen by this check; hypridle's own on-resume, when it
//     works, covers that.
// hypridle's on-resume still calls wake() too; wake() is idempotent.
// Nothing runs while nothing is armed: the monitor is disabled and the timer
// stopped.
//
// The level to go back to is kept in $XDG_RUNTIME_DIR/rime-shell/idle-dim.json
// while the panel is dimmed, so a Shell that is reloaded or restarted while
// dimmed puts the level back when it starts instead of leaving the panel at
// 10%. The file is removed once the level is back.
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
    // screenOff() has run and wake() has not.
    property bool screenIsOff: false

    readonly property string idleState: root.screenIsOff ? "off" : (root.dimmed ? "dimmed" : "awake")

    // The dim level, as a fraction of the panel's maximum.
    readonly property real dimFraction: 0.10

    // The raw level to go back to, or -1 when there is nothing to restore.
    property int _savedRaw: -1
    property bool _dimApplied: false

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
        root._applyDim()
    }

    function screenOff() {
        root.screenIsOff = true
        root._arm()
    }

    function wake() {
        const wasOff = root.screenIsOff
        root._disarm()
        if (root.dimmed && root._savedRaw >= 0)
            BrightnessService.setRaw(root._savedRaw)
        root._savedRaw = -1
        root.dimmed = false
        root._dimApplied = false
        root.screenIsOff = false
        root._persist()
        if (wasOff)
            root._dpmsOn.running = true
    }

    // ── The dim itself ──────────────────────────────────────────────────────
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
        if (root._savedRaw < 0) {
            if (BrightnessService.raw <= level)
                return   // never raise the panel; nothing to restore
            root._savedRaw = BrightnessService.raw
        }
        if (BrightnessService.raw > level)
            BrightnessService.setRaw(level)
        root._persist()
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

    readonly property Timer _deadline: Timer {
        interval: 1500
        repeat: false
        onTriggered: {
            if (root._armed && !root._sawIdle)
                root.wake()
        }
    }

    readonly property Process _dpmsOn: Process {
        command: ["bash", Quickshell.shellDir + "/src/scripts/DpmsControl.sh", "on"]
        running: false
        stderr: SplitParser {
            onRead: data => console.warn("IdleDimService: " + data)
        }
    }

    // ── The saved level, across a reload or a restart ──────────────────────
    // One writer process at a time; a change while it runs runs it again, so
    // the file always ends as the last state.
    function _persist() {
        if (root.path === "")
            return
        if (root._persistProc.running) {
            root._persistAgain = true
            return
        }
        const keep = root.dimmed && root._savedRaw >= 0
        const text = keep ? JSON.stringify({
            "device": BrightnessService.device,
            "raw": root._savedRaw
        }) : ""
        root._persistProc.command = ["sh", "-c",
            "umask 077; d=$1; f=$2; " +
            "if [ -z \"$3\" ]; then rm -f -- \"$f\"; exit 0; fi; " +
            "mkdir -p -- \"$d\" && t=\"$d/.idle-dim.json.$$\" && " +
            "printf '%s\\n' \"$3\" > \"$t\" && mv -f -- \"$t\" \"$f\"",
            "sh", root.dir, root.path, text]
        root._persistProc.running = true
    }
    property bool _persistAgain: false
    readonly property Process _persistProc: Process {
        running: false
        onExited: function (exitCode, exitStatus) {
            if (exitCode !== 0)
                console.warn("IdleDimService: could not update " + root.path + " (exit " + exitCode + ")")
            if (root._persistAgain) {
                root._persistAgain = false
                root._persist()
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
    property string _startDevice: ""
    property int _startRaw: -1

    // Once BrightnessService knows the panel: put a previous Shell's saved
    // level back, unless a dim has already arrived in this one, which then
    // keeps that level as its own (the panel is still dimmed).
    function _settleStart() {
        if (root._startRaw < 0 || !BrightnessService.discovered)
            return
        const raw = root._startRaw
        root._startRaw = -1
        const usable = BrightnessService.max > 0 && raw <= BrightnessService.max
                       && root._startDevice === BrightnessService.device
        if (usable && root.dimmed && !root._dimApplied)
            root._savedRaw = raw
        else if (usable)
            BrightnessService.setRaw(raw)
        root._persist()
    }

    readonly property Connections _backlight: Connections {
        target: BrightnessService
        function onDiscoveredChanged() {
            root._settleStart()
            root._applyDim()
        }
    }

    Component.onCompleted: {
        if (root.path === "")
            return
        const text = String(root._startFile.text() || "").trim()
        if (text === "")
            return
        try {
            const v = JSON.parse(text)
            if (v !== null && typeof v === "object" && Number.isInteger(v.raw) && v.raw > 0) {
                root._startDevice = String(v.device || "")
                root._startRaw = v.raw
            }
        } catch (e) {
        }
        if (root._startRaw < 0)
            root._persist()      // unreadable: drop it
        else
            root._settleStart()
    }
}
