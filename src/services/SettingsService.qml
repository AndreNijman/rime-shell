pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../theme/motion.js" as MotionTable

// ─────────────────────────────────────────────────────────────────────────────
// SettingsService — single source of truth for user-tunable shell metrics &
// behavior. Persisted to  ~/.config/rime-shell/src/user_data/settings.json.
//
// Metrics.qml binds its configurable properties to these, so any change here
// reflows the live shell (border radius, notch size, animation speed, …) and
// is written back to disk (debounced).
//
// Defaults MUST match the historical Metrics literals so a fresh install with
// no settings.json behaves identically to before.
// ─────────────────────────────────────────────────────────────────────────────
QtObject {
    id: root

    // ── Persisted values (defaults = original Metrics literals) ───────────────
    // Appearance
    property int  cornerRadius: 17
    property int  borderWidth:  6
    property int  notchRadius:  15
    property int  notchHeight:  40

    // ── The top bar (Settings → Appearance → Top bar) ────────────────────────
    // "drift" is Rime's look. Drift, Floe and Thaw are three shapes of one bar
    // (src/bar/), the last two marked Experimental; "classic" is the legacy bar
    // with three notches (windows/TopBar.qml).
    property string barStyle:   "drift"    // "drift" | "floe" | "thaw" | "classic"
    readonly property bool newBar: barStyle !== "classic"
    // The new bars' own shape (Settings → Appearance → Shape), as bar/plates.js
    // takes it. The height is one for all three; the rest is each style's own,
    // because a good corner on Drift is not one on Floe. Classic's are above.
    property int  barHeight:    36
    property int  driftRadius:  12   // the plates' lower corners
    property int  driftCurve:   10   // where they flow into the screen's edge
    property int  driftSlant:   30   // degrees, the cut between two plates
    property int  driftGap:     5
    property int  floeRadius:   15
    property int  floeGap:      7
    property int  floeDrop:     6    // from the screen's edge
    readonly property var barShape: ({
        height: barHeight,
        driftRadius: driftRadius, driftCurve: driftCurve, driftSlant: driftSlant, driftGap: driftGap,
        floeRadius: floeRadius, floeGap: floeGap, floeDrop: floeDrop
    })

    // Layout & behavior
    // Read by nothing that draws: the top bar is always shown (outside a
    // fullscreen window and Focus Mode). Its switch in Settings → Layout did
    // nothing and is gone; the key stays so existing settings.json files, and
    // the tools that write one, keep loading unchanged.
    property bool barEnabled:        false
    property int  spacing:           10
    property int  exclusionGap:      34
    property bool reduceMotion:      false

    // ── Motion speed ─────────────────────────────────────────────────────────
    // A preset — "snappy", "balanced", "relaxed" — and an advanced multiplier on
    // top of it (0 = no motion at all, 2.5 = the slowest the page offers). They
    // replace the old `animDuration` milliseconds, which set every large surface
    // to the same length and could not say "hovers fast, the Dashboard slower";
    // theme/Motion.qml turns these two into per-role durations. A settings.json
    // that still carries animDuration is migrated on load (see _initProc).
    property string motionSpeed:     "balanced"
    property real   motionScale:     1.0

    // ── Display scaling ──────────────────────────────────────────────────────
    // "auto" derives a factor from the reference screen's height; "manual" uses
    // scaleManual verbatim. scaleScreen names the output that drives the auto
    // factor (empty = the tallest connected one), which is how a mixed-DPI desk
    // picks the monitor it actually works on. See theme/Metrics.qml.
    property string scaleMode:       "auto"
    property real   scaleManual:     1.0
    property string scaleScreen:     ""

    // Absolute path to a dedicated lock-screen background. Empty means "follow
    // the current desktop wallpaper", which is the historical behaviour.
    property string lockBackground:  ""
    property string lockStyle:       "drift"    // "drift" | "classic"

    // ── Night light ──────────────────────────────────────────────────────────
    // Kelvin. 6500 is neutral on both mechanisms, so the slider's top end is
    // "no shift at all" rather than a warmer white. 5600 is what the tile has
    // always used — it was a literal inside the hyprsunset invocation and there
    // was no way to change it — so the default is that, and a user who never
    // touches the slider sees exactly the shift they saw before.
    property int nightLightTemp: 5600

    property int  dashboardWidth:    900
    property int  dashboardHeight:   520
    property int  notificationsWidth: 400

    // ── Bar readouts, clock, recordings, avatar (2026-09-27) ─────────────────
    // Andre: "make the sound percentage and the battery percentage always
    // visible … 12/24h clock … system default, or 12 or 24 … screen recording
    // save directory … a custom avatar". Every default is what the shell did
    // before: percentages on hover only, the locale's clock (C.UTF-8 → 24 h),
    // ~/Videos/screen_recordings, the avatar drawn from the wallpaper.
    property bool   showVolumePercent:  false
    property bool   showBatteryPercent: false
    property string clockFormat:        "system"   // "system" | "12" | "24"
    // The bar clock's seconds and date. They were hidden clicks (left for
    // seconds, right for the date) and reset with every shell start; a left
    // click now opens the calendar, and these are the settings in its place.
    property bool   clockSeconds:       false
    property bool   clockShowDate:      false
    property string recordingDir:       ""         // empty → ~/Videos/screen_recordings
    property string avatarPath:         ""         // empty → a still of the wallpaper

    // ── What's new after an update (2026-09-29) ─────────────────────────────
    // ReleaseService opens the booted release's page on rimeos.com once after
    // an update (rimeos.com spec §7.4, "Open what's new after an update",
    // default on). Off: a notification offers the page instead.
    property bool   openReleaseNotes:   true

    // ── Window layout (2026-09-29) ───────────────────────────────────────────
    // The tiling layout chosen from the bar's layout menu. Hyprland forgets a
    // layout set at runtime at every config reload and every login, so the
    // choice is kept here and the Hyprland backend puts it back. Empty = never
    // chosen: the config's own layout stands, which is what the shell did
    // before.
    property string windowLayout:       ""         // "" | dwindle | master | monocle | scrolling

    // ── Do Not Disturb follows your phone (2026-11-18) ──────────────────────
    // Rime Remote's Focus sync, this computer's half (rime-os contract §2.9):
    // on, a paired phone's Do Not Disturb sets the Shell's and a toggle here
    // runs `rime remote focus on|off`. Off by default: PhoneFocusService
    // neither reads the phone's state nor tells any phone anything.
    property bool   phoneFocus:         false
    // "Send my clipboard to my phone" (contract §2.10): on, each text copied
    // here goes to the paired phones that asked for it. Off by default:
    // PhoneClipboardService does not watch the clipboard at all.
    property bool   phoneClipboard:     false

    // ── Agent features ───────────────────────────────────────────────────────
    // Everything the Shell shows or runs for coding agents: the Dashboard's
    // Agents page, the Agents settings, their search rows, shortcuts, IPC
    // answers and notifications, push to talk, and the polling behind them. Off
    // by default. It is only the Shell's side: `rime agent` works the same
    // either way, and so does keeping agent work running with the lid closed.
    property bool   agentsEnabled:      false

    // ── Rime on a phone (2026-12-28) ─────────────────────────────────────────
    // Read by the phone shell only (src/mobile/), set in its Settings app.
    // appScale: the compositor's scale on the phone's panel (PhoneScale).
    // screenTimeout: seconds without a touch until the screen locks and goes
    // dark (PhoneIdle). backLeft/backRight: whether a swipe in from that side is
    // Back, and backEdge how wide its strip is, in 1/411 of the screen; an app
    // gets no touch there. pillHoldMs: how long the bottom bar is held for quick
    // settings, 0 for never. navButtons: buttons along the bottom instead of all of
    // those swipes. suggestWords: three words above the keys.
    // haptics: how strong the short ticks under a finger are (Haptics), keyHaptics:
    // whether keys and digits have one. lockNotifications: what the lock screen says of
    // them: the app and how many, everything, or nothing.
    property real   appScale:           2.5
    property int    screenTimeout:      60
    property bool   backLeft:           true
    property bool   backRight:          true
    property int    backEdge:           12
    property int    pillHoldMs:         350
    property bool   navButtons:         false
    property bool   suggestWords:       true
    property string haptics:            "medium"   // "off" | "light" | "medium" | "strong"
    property bool   keyHaptics:         true
    property string lockNotifications:  "hidden"   // "hidden" | "all" | "none"
    property string iconStyle:          "colour"   // "colour" | "tinted"

    /// A path a person typed, made absolute: "~" and "$HOME" expanded.
    function expandPath(p) {
        let d = String(p || "").trim()
        const home = Quickshell.env("HOME") || ""
        if (d === "~" || d.startsWith("~/")) d = home + d.slice(1)
        else if (d === "$HOME" || d.startsWith("$HOME/")) d = home + d.slice(5)
        return d
    }
    // The chosen avatar as a file path; "" = follow the wallpaper.
    readonly property string avatarFile: expandPath(avatarPath)

    // ── Derived (not persisted) ───────────────────────────────────────────────
    // The one duration the shell ran on before theme/Motion.qml: what 320 ms
    // became at the user's speed, still 0 when reduce-motion is on. Kept for the
    // callers not yet migrated to a semantic token; nothing new should read it.
    readonly property int effectiveAnim: reduceMotion ? 0 : MotionTable.legacyDuration(
        MotionTable.speedScale(motionSpeed, motionScale), false)

    // ── Ordered schema — drives (de)serialization & reset ─────────────────────
    readonly property var _keys: [
        "cornerRadius", "borderWidth", "notchRadius", "notchHeight", "barStyle",
        "barHeight", "driftRadius", "driftCurve", "driftSlant", "driftGap", "floeRadius", "floeGap", "floeDrop",
        "barEnabled", "spacing", "exclusionGap", "reduceMotion",
        "motionSpeed", "motionScale",
        "dashboardWidth", "dashboardHeight", "notificationsWidth",
        "lockBackground", "lockStyle", "scaleMode", "scaleManual", "scaleScreen",
        "nightLightTemp",
        "showVolumePercent", "showBatteryPercent", "clockFormat", "recordingDir", "avatarPath",
        "windowLayout", "openReleaseNotes", "phoneFocus", "phoneClipboard", "agentsEnabled",
        "clockSeconds", "clockShowDate",
        "appScale", "screenTimeout", "backLeft", "backRight", "backEdge", "pillHoldMs", "navButtons", "suggestWords",
        "haptics", "keyHaptics",
        "lockNotifications", "iconStyle"
    ]
    readonly property var _defaults: ({
        cornerRadius: 17, borderWidth: 6, notchRadius: 15, notchHeight: 40, barStyle: "drift",
        barHeight: 36, driftRadius: 12, driftCurve: 10, driftSlant: 30, driftGap: 5, floeRadius: 15, floeGap: 7, floeDrop: 6,
        barEnabled: false, spacing: 10, exclusionGap: 34,
        reduceMotion: false, motionSpeed: "balanced", motionScale: 1.0,
        dashboardWidth: 900, dashboardHeight: 520,
        notificationsWidth: 400,
        lockBackground: "",
        lockStyle: "drift",
        scaleMode: "auto", scaleManual: 1.0, scaleScreen: "",
        nightLightTemp: 5600,
        showVolumePercent: false, showBatteryPercent: false, clockFormat: "system",
        recordingDir: "", avatarPath: "",
        windowLayout: "",
        openReleaseNotes: true,
        phoneFocus: false,
        phoneClipboard: false,
        agentsEnabled: false,
        clockSeconds: false, clockShowDate: false,
        appScale: 2.5, screenTimeout: 60,
        backLeft: true, backRight: true, backEdge: 12, pillHoldMs: 350, navButtons: false, suggestWords: true,
        haptics: "medium", keyHaptics: true,
        lockNotifications: "hidden", iconStyle: "colour"
    })

    // Bounds used by the UI sliders AND clamped on load so a hand-edited file
    // can never wedge the shell into an unusable geometry.
    readonly property var _bounds: ({
        cornerRadius:      [0, 40], borderWidth:  [0, 24],
        notchRadius:       [0, 30], notchHeight:  [24, 72],
        barHeight: [28, 56], driftRadius: [0, 24], driftCurve: [0, 20], driftSlant: [0, 45], driftGap: [2, 16], floeRadius: [0, 28], floeGap: [2, 20], floeDrop: [2, 20],
        spacing:           [0, 40], exclusionGap: [0, 80],
        motionScale:       [0, 2.5],
        dashboardWidth:    [700, 1400], dashboardHeight: [360, 900],
        notificationsWidth:[280, 640],
        // A scale below 0.5 makes the shell unreadable and above 3.0 makes it
        // unusable; either way the user would have to hand-edit the file to
        // recover, so clamp on load as well as in the UI.
        scaleManual:       [0.5, 3.0],
        // 1000K is the warmest either tool will take and 6500K is neutral.
        // Above neutral both start ADDING blue, which is the opposite of what
        // a control called Night Light is for.
        nightLightTemp:    [1000, 6500],
        // Below 2 an app on the phone is too small to touch, above 3.5 it no
        // longer fits; under 15 s the screen goes while it is being read.
        appScale:          [2.0, 3.5],
        screenTimeout:     [15, 1800],
        backEdge:          [12, 32],
        pillHoldMs:        [0, 700]
    })

    // Not named isDefault: a property of that name hides the function below,
    // and every row's own "Reset" asks the function.
    readonly property bool allDefault: {
        for (var i = 0; i < _keys.length; i++) {
            var k = _keys[i]
            if (root[k] !== _defaults[k]) return false
        }
        return true
    }

    // Keys whose value is a real rather than a whole number. Without this
    // scaleManual would be parseInt'd and 1.25 would silently become 1.
    readonly property var _realKeys: ["scaleManual", "motionScale", "appScale"]

    // String settings that only take one of a fixed set. Anything else — a
    // hand-edited typo — falls back to the default instead of reaching Motion
    // as a preset name nobody defined.
    readonly property var _choices: ({
        barStyle: ["drift", "floe", "thaw", "classic"],
        lockStyle: ["drift", "classic"],
        motionSpeed: ["snappy", "balanced", "relaxed"],
        clockFormat: ["system", "12", "24"],
        lockNotifications: ["hidden", "all", "none"],
        iconStyle: ["colour", "tinted"],
        windowLayout: ["", "dwindle", "master", "monocle", "scrolling"]
    })
    function _choice(k, v) {
        var c = _choices[k]
        if (!c) return v
        return c.indexOf(v) >= 0 ? v : _defaults[k]
    }

    // Which move of the look a settings.json has been through. Every save writes
    // every key, so a file from before Drift became the look says "classic"
    // whether or not anybody chose it. A file without this number is therefore
    // moved to Drift once, whatever it says (the bar, and the login and lock
    // screens), and saved with the number; from then on the choice made in
    // Settings stands. Not in _keys: "Reset look and layout" must not forget it.
    // The login screen's publisher (rime-os, rime-greet-wallpaper) reads this
    // number too.
    readonly property int _lookVersion: 1
    function _lookMoved(o) { return !(parseInt(o.lookVersion) >= root._lookVersion) }
    function _barStyleOf(o) {
        return root._lookMoved(o) || o.barStyle === undefined ? root._defaults.barStyle
                                                              : root._choice("barStyle", String(o.barStyle))
    }

    function _clampInt(k, v) {
        var b = _bounds[k]
        var n = (_realKeys.indexOf(k) >= 0) ? parseFloat(v) : parseInt(v)
        if (isNaN(n)) return _defaults[k]
        if (!b) return n
        return Math.max(b[0], Math.min(b[1], n))
    }

    // ── State ─────────────────────────────────────────────────────────────────
    property bool _loaded: false
    readonly property string _cfgPath:
        Quickshell.env("HOME") + "/.config/rime-shell/src/user_data/settings.json"

    // ── Setters (clamp + persist) ─────────────────────────────────────────────
    // The UI calls set(key, value); bindings update live, then a debounced write.
    function set(key, value) {
        if (_keys.indexOf(key) < 0) return
        if (typeof _defaults[key] === "boolean")
            root[key] = !!value
        else if (typeof _defaults[key] === "string")
            root[key] = _choice(key, value === undefined || value === null ? "" : String(value))
        else
            root[key] = _clampInt(key, value)
    }

    function isDefault(key) {
        return _keys.indexOf(key) < 0 || root[key] === _defaults[key]
    }

    function reset(key) {
        if (_keys.indexOf(key) >= 0) root[key] = _defaults[key]
    }

    function resetAll() {
        for (var i = 0; i < _keys.length; i++)
            root[_keys[i]] = _defaults[_keys[i]]
    }

    // ── Persist on any change (debounced) ─────────────────────────────────────
    onCornerRadiusChanged:      _scheduleSave()
    onBorderWidthChanged:       _scheduleSave()
    onNotchRadiusChanged:       _scheduleSave()
    onNotchHeightChanged:       _scheduleSave()
    onBarStyleChanged:          _scheduleSave()
    onBarHeightChanged:           _scheduleSave()
    onDriftRadiusChanged:         _scheduleSave()
    onDriftCurveChanged:          _scheduleSave()
    onDriftSlantChanged:          _scheduleSave()
    onDriftGapChanged:            _scheduleSave()
    onFloeRadiusChanged:          _scheduleSave()
    onFloeGapChanged:             _scheduleSave()
    onFloeDropChanged:            _scheduleSave()
    onBarEnabledChanged:        _scheduleSave()
    onSpacingChanged:           _scheduleSave()
    onExclusionGapChanged:      _scheduleSave()
    onReduceMotionChanged:      { _scheduleSave(); _scheduleGreetPublish() }
    onMotionSpeedChanged:       { _scheduleSave(); _scheduleGreetPublish() }
    onMotionScaleChanged:       { _scheduleSave(); _scheduleGreetPublish() }
    onDashboardWidthChanged:    _scheduleSave()
    onDashboardHeightChanged:   _scheduleSave()
    onNotificationsWidthChanged:_scheduleSave()
    onLockBackgroundChanged:    _scheduleSave()
    onLockStyleChanged:         { _scheduleSave(); _scheduleGreetPublish() }
    onScaleModeChanged:         _scheduleSave()
    onScaleManualChanged:       _scheduleSave()
    onScaleScreenChanged:       _scheduleSave()
    onNightLightTempChanged:    _scheduleSave()
    onShowVolumePercentChanged: _scheduleSave()
    onShowBatteryPercentChanged:_scheduleSave()
    onClockFormatChanged:       _scheduleSave()
    onClockSecondsChanged:      _scheduleSave()
    onClockShowDateChanged:     _scheduleSave()
    onRecordingDirChanged:      _scheduleSave()
    onAvatarPathChanged:        _scheduleSave()
    onWindowLayoutChanged:      _scheduleSave()
    onOpenReleaseNotesChanged:  _scheduleSave()
    onPhoneFocusChanged:        _scheduleSave()
    onPhoneClipboardChanged:    _scheduleSave()
    onAgentsEnabledChanged:     _scheduleSave()
    onAppScaleChanged:          _scheduleSave()
    onScreenTimeoutChanged:     _scheduleSave()
    onBackLeftChanged:          _scheduleSave()
    onBackRightChanged:         _scheduleSave()
    onBackEdgeChanged:          _scheduleSave()
    onPillHoldMsChanged:        _scheduleSave()
    onNavButtonsChanged:        _scheduleSave()
    onSuggestWordsChanged:      _scheduleSave()
    onHapticsChanged:           _scheduleSave()
    onKeyHapticsChanged:        _scheduleSave()
    onLockNotificationsChanged: _scheduleSave()
    onIconStyleChanged:         _scheduleSave()

    function _scheduleSave() { if (_loaded) _saveTimer.restart() }

    // ── The login screen follows the motion settings and the lock's style ────
    // The greeter runs before any session and cannot read this file, so the
    // same root helper that publishes the wallpaper and accent for it
    // (/usr/libexec/rime-greet-wallpaper, called by WallpaperService) also
    // publishes these four, validated, to /var/lib/rime-greet/motion/<user>.
    // Waited out well past the 350 ms save debounce, because the helper reads
    // the file on disk. Best-effort and silent: `sudo -n` never prompts, and
    // on a host without the helper nothing happens at all.
    function _scheduleGreetPublish() { if (_loaded) _greetPublishTimer.restart() }
    property var _greetPublishTimer: Timer {
        interval: 1500; repeat: false
        onTriggered: root._greetPublish.running = true
    }
    property var _greetPublish: Process {
        command: ["sh", "-c",
            "if [ -x /usr/libexec/rime-greet-wallpaper ]; then " +
            "sudo -n /usr/libexec/rime-greet-wallpaper >/dev/null 2>&1 || true; " +
            "fi; exit 0"]
        running: false
    }

    property var _saveTimer: Timer {
        interval: 350; repeat: false
        onTriggered: root._save()
    }

    // ── Load ──────────────────────────────────────────────────────────────────
    property var _initProc: Process {
        command: ["bash", "-c",
            "[ -f '" + root._cfgPath + "' ] || " +
            "(mkdir -p \"$(dirname '" + root._cfgPath + "')\" && printf '%s' '{}' > '" + root._cfgPath + "'); " +
            "cat '" + root._cfgPath + "'"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                var moved = false
                try {
                    var o = JSON.parse(text.trim() || "{}")
                    // A file from before the motion system carries the old
                    // single duration instead. Its ratio to the old default is
                    // exactly what motionScale means, so a user who had slowed
                    // the shell to 480 ms keeps a 1.5x shell rather than being
                    // silently reset to the default speed.
                    if (o.motionScale === undefined && o.animDuration !== undefined) {
                        var legacy = parseFloat(o.animDuration)
                        if (!isNaN(legacy))
                            o.motionScale = Math.round(legacy / 320 * 100) / 100
                    }
                    moved = root._lookMoved(o)
                    o.barStyle = root._barStyleOf(o)
                    if (moved) o.lockStyle = root._defaults.lockStyle
                    for (var i = 0; i < root._keys.length; i++) {
                        var k = root._keys[i]
                        if (o[k] === undefined) continue
                        if (typeof root._defaults[k] === "boolean")
                            root[k] = !!o[k]
                        else if (typeof root._defaults[k] === "string")
                            root[k] = root._choice(k, String(o[k]))
                        else
                            root[k] = root._clampInt(k, o[k])
                    }
                } catch (e) {
                    console.log("SettingsService: parse failed:", e)
                }
                root._loaded = true
                if (moved) root._scheduleSave()   // once: the file now says so
                console.log("SettingsService: loaded settings.")
            }
        }
    }

    // ── Save ──────────────────────────────────────────────────────────────────
    //
    // Non-empty when the last write was refused. Six settings pages write
    // through this service and every one of them wrote as you dragged, so a
    // home directory the shell could not write to looked exactly like one it
    // could: the slider moved, the shell reflowed, and the value was gone at
    // the next login. The pages show this on their CfgLifecycle line
    // (roadmap P0-023, criterion 4).
    property string lastError: ""

    property var _saveProc: Process {
        command: []
        running: false
        onExited: function(code, status) {
            root.lastError = code === 0
                ? ""
                : "Could not write " + root._cfgPath + " (exit " + code
                  + "). Settings changed here will be gone at the next login."
        }
    }

    function _save() {
        var o = { lookVersion: root._lookVersion }
        for (var i = 0; i < _keys.length; i++) o[_keys[i]] = root[_keys[i]]
        var json = JSON.stringify(o)
        // JSON and path go in as positional arguments rather than spliced into
        // the script, the rule KeybindService and Compositor already follow.
        //
        // Not a bug fix, and the commit that introduced it said it was: the
        // form this replaced escaped apostrophes correctly ('\'' for each one)
        // and `lockBackground` with a quote in it round-tripped. What it
        // removes is the need to hold that argument in your head — and the
        // path, which was spliced unescaped, so a $HOME with a quote in it
        // really did break it.
        _saveProc.command = ["bash", "-c",
            "mkdir -p \"$(dirname \"$2\")\" && printf '%s' \"$1\" > \"$2\"",
            "--", json, root._cfgPath]
        _saveProc.running = false
        _saveProc.running = true
    }

    // Everything else in the file may arrive a moment after the shell starts;
    // which bar to build may not, or every login with another bar than Drift
    // would show Drift first and then swap it. So this one key is read before
    // anything is built, and the new bar's shape with it.
    property FileView _early: FileView {
        path: root._cfgPath
        blockLoading: true
        printErrors: false
    }
    Component.onCompleted: {
        try {
            const saved = JSON.parse(root._early.text() || "{}")
            root.barStyle = root._barStyleOf(saved)
            for (const k of ["barHeight"].concat(Object.keys(root.barShape)))
                if (saved[k] !== undefined && root._defaults[k] !== undefined) root[k] = root._clampInt(k, saved[k])
        } catch (e) {}   // _initProc below reports a file that does not parse
        _initProc.running = true
    }
}
