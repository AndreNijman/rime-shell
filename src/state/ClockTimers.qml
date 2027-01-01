pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../"
import "../components"

// The Dashboard's timer, stopwatch and alarms. The classic Clock card
// (services/home/ClockCard.qml) and the new top bar's (bar/panels) are views of
// it, so a timer runs on whichever of them is shown, or neither. What the bar
// shows of it is in ClockState.
Singleton {
    id: root

    // Views in front of a person now (ServiceRef): they want the seconds.
    property int refCount: 0

    // ── Clock ─────────────────────────────────────────────────────────────────
    property string _hm:       "00:00"
    property string _hStr:     "00"
    property string _mStr:     "00"
    property string _sec:      "00"
    property string _mer:      ""
    Connections { target: Time; function onUse24hChanged() { root._tick() } }
    property int    _currentH: 0
    property int    _currentM: 0

    // ── Timer ─────────────────────────────────────────────────────────────────
    property int  _timerTotal:   10 * 60
    property int  _timerLeft:    10 * 60
    property bool _timerRunning: false
    property bool _timerStarted: false
    property bool _timerFired:   false

    // ── Stopwatch ─────────────────────────────────────────────────────────────
    property int  _swMs:      0
    property bool _swRunning: false
    property bool _swStarted:   false

    // ── Alarms ────────────────────────────────────────────────────────────────
    property var  _alarms:     []
    property int  _alarmIdSeq: 0

    // ── Notification ─────────────────────────────────────────────────────────
    Process {
        id: notifyProc
        command: []
        running: false
    }

    function _notify(title, body) {
        notifyProc.command = ["notify-send", "-a", "Rime Shell", "-i", "alarm", title, body]
        notifyProc.running = false
        notifyProc.running = true
    }

    // ── Master tick ───────────────────────────────────────────────────────────
    // Second-precision work, and therefore a second-precision wakeup, is only
    // needed when a human can see the seconds tick or when something is
    // genuinely counting. A stopwatch or countdown must keep running while the
    // dashboard is closed, so those force it on; idle with nothing running and
    // the dashboard shut, the card costs nothing.
    //
    // Alarms are handled separately, below, on the always-live minute clock —
    // they must fire with the dashboard closed, and checking them once a second
    // was never necessary since they have minute resolution.
    readonly property bool _needsSeconds: root.refCount > 0 || root._swRunning || root._timerRunning

    ServiceRef {
        service: Time
        active: root._needsSeconds
    }

    Connections {
        target: Time
        enabled: root._needsSeconds

        function onSecondsDateChanged() {
            root._tick()
            if (root._swRunning) root._swMs += 1000
            if (root._timerRunning && root._timerLeft > 0) {
                root._timerLeft--
                if (root._timerLeft === 0) {
                    root._timerRunning = false
                    if (!root._timerFired) {
                        root._timerFired = true
                        root._notify("Timer finished",
                            "Your " + root._timerTotalLabel() + " timer is done.")
                    }
                }
            }
            root._syncState()
        }
    }

    // Alarm checks ride the minute clock, which is always running and wakes the
    // process 60x less often than the old 1 Hz tick did.
    Connections {
        target: Time

        function onDateChanged() {
            root._tick()
            root._checkAlarms()
            root._syncState()
        }
    }

    Component.onCompleted: { _tick(); _syncState() }

    // ── Helpers ───────────────────────────────────────────────────────────────
    function _zp(n) { return n < 10 ? "0"+n : ""+n }

    function _tick() {
        var d = new Date()
        var h = d.getHours(), m = d.getMinutes(), s = d.getSeconds()
        _currentH = h; _currentM = m
        _hm  = _zp(h) + ":" + _zp(m) + ":" + _zp(s)
        // 12 or 24 h (Time.use24h, from SettingsService.clockFormat).
        _hStr = _zp(Time.use24h ? h : (h % 12 || 12))
        _mer  = Time.use24h ? "" : (h < 12 ? "AM" : "PM")
        _mStr = _zp(m)
        _sec = _zp(s)
    }

    function _timerDisplay() {
        var h = Math.floor(_timerLeft / 3600)
        var m = Math.floor((_timerLeft % 3600) / 60)
        var s = _timerLeft % 60
        return h > 0
            ? _zp(h) + ":" + _zp(m) + ":" + _zp(s)
            : _zp(m) + ":" + _zp(s)
    }

    function _timerTotalLabel() {
        var h = Math.floor(_timerTotal / 3600)
        var m = Math.floor((_timerTotal % 3600) / 60)
        return h > 0 ? h + "h " + _zp(m) + "m" : m + "m"
    }

    function _timerProgress() {
        return _timerTotal > 0 ? (_timerTotal - _timerLeft) / _timerTotal : 0
    }

    function _swDisplay() {
        var t = Math.floor(_swMs / 1000)
        return _zp(Math.floor(t / 60)) + ":" + _zp(t % 60)
    }

    function _checkAlarms() {
        var list = _alarms.slice(), changed = false
        for (var i = 0; i < list.length; i++) {
            var a = list[i]
            if (!a.enabled) continue
            if (a.hour === _currentH && a.minute === _currentM && !a.firedToday) {
                list[i] = Object.assign({}, a, { firedToday: true })
                changed = true
                _notify("Alarm", (a.label !== "" ? a.label : "Alarm") +
                        " — " + _zp(a.hour) + ":" + _zp(a.minute))
            }
            if (a.firedToday && !(a.hour === _currentH && a.minute === _currentM)) {
                list[i] = Object.assign({}, a, { firedToday: false })
                changed = true
            }
        }
        if (changed) _alarms = list
    }

    function _addAlarm(hour, minute) {
        var list = _alarms.slice()
        list.push({
            id:         _alarmIdSeq++,
            hour:       hour,
            minute:     minute,
            label:      "",
            enabled:    true,
            firedToday: false
        })
        _alarms  = list
        _syncState()
    }

    function _toggleAlarm(id) {
        var list = _alarms.slice()
        for (var i = 0; i < list.length; i++) {
            if (list[i].id === id) {
                list[i] = Object.assign({}, list[i], { enabled: !list[i].enabled })
                break
            }
        }
        _alarms = list
        _syncState()
    }

    // Seconds; it is ready to start.
    function setTimer(total) {
        root._timerTotal   = total
        root._timerLeft    = total
        root._timerRunning = false
        root._timerFired   = false
        root._syncState()
    }
    function toggleTimer() {
        root._timerRunning = !root._timerRunning
        root._timerStarted = true
        root._timerFired   = false
        root._syncState()
    }
    function resetTimer() {
        root._timerLeft    = root._timerTotal
        root._timerRunning = false
        root._timerFired   = false
        root._timerStarted = false
        root._syncState()
    }
    function toggleStopwatch() { root._swRunning = !root._swRunning; root._swStarted = true; root._syncState() }
    function resetStopwatch()  { root._swMs = 0; root._swRunning = false; root._swStarted = false; root._syncState() }
    // The next five minutes on the clock, for a new alarm: [hours, minutes].
    function nextFive() {
        const d = new Date(), m = Math.ceil((d.getHours() * 60 + d.getMinutes() + 1) / 5) * 5
        return [Math.floor(m / 60) % 24, m % 60]
    }

    function _deleteAlarm(id) {
        _alarms = _alarms.filter(function(a) { return a.id !== id })
        _syncState()
    }

    function _syncState() {
        ClockState.timerRunning = _timerRunning
        ClockState.timerLeft    = _timerLeft
        ClockState.timerTotal   = _timerTotal
        ClockState.timerDisplay = _timerDisplay()
        ClockState.swRunning    = _swRunning
        ClockState.swDisplay    = _swDisplay()
        ClockState.alarms       = _alarms
        ClockState.swStarted    = _swStarted
        ClockState.timerStarted = _timerStarted

        var now = _currentH * 60 + _currentM, best = null
        for (var i = 0; i < _alarms.length; i++) {
            var a = _alarms[i]
            if (!a.enabled) continue
            var t    = a.hour * 60 + a.minute
            var diff = t >= now ? t - now : t + 1440 - now
            if (best === null || diff < best.minsUntil)
                best = { hour: a.hour, minute: a.minute, label: a.label, minsUntil: diff }
        }
        ClockState.nextAlarm = best
    }
    
    Connections {
        target: ClockState
      
        function onSwRunningChanged() {
            // Sync internal state if the singleton is changed externally (e.g., from the notch)
            if (root._swRunning !== ClockState.swRunning) {
                root._swRunning = ClockState.swRunning
            }
        }
        
        function onRequestStopwatchReset() {
            root._swMs = 0
            root._swRunning = false
            root._swStarted = false
            root._syncState()
        }
        
        function onTimerRunningChanged() {
            if (root._timerRunning !== ClockState.timerRunning) {
                root._timerRunning = ClockState.timerRunning
            }
        }
        
        function onRequestTimerReset() {
            root._timerLeft    = root._timerTotal
            root._timerRunning = false
            root._timerStarted = false
            root._syncState()
        }
    }
}
