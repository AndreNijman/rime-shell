import QtQuick
import "../../"
import "../../components"
import "../../components/controls"

// ClockCard — Clock / Timer / Alarm / Stopwatch

StatCard {
    id: root
    padding: 0

    // Set by DashHome: "this card is genuinely in front of a user". Gates the
    // second-precision tick; a running stopwatch or countdown overrides it.
    property bool onScreen: false

    // ── Mode ──────────────────────────────────────────────────────────────────
    property string _mode: "clock"

    // The time, the timer, the stopwatch and the alarms are ClockTimers'
    // (state/), which goes on while no card is shown.
    ServiceRef { service: ClockTimers; active: root.onScreen }

    property bool _addTimerOpen: false
    property bool _addOpen:    false
    property int  _addHour:    7
    property int  _addMinute:  0

    // Every alarm edit replaces _alarms and the list rebuilds each row, so the
    // row whose button was pressed is gone by the next line. A keyboard toggle
    // puts focus back on the rebuilt row's toggle; call it BEFORE the edit.
    function _refocusAlarm(id) {
        Qt.callLater(function () {
            for (var i = 0; i < alarmList.count; i++) {
                const row = alarmList.itemAtIndex(i)
                if (row && row.modelData.id === id) { row.focusToggle(); return }
            }
        })
    }

    // ── UI ────────────────────────────────────────────────────────────────────
    Item {
        anchors.fill: parent

        // ── Tab bar ───────────────────────────────────────────────────────────
        // Declared first though drawn at the bottom: Tab follows declaration
        // order, and a tab list is followed by its panel — choose the mode,
        // then Tab into it (it came after the panel, so Tab left the card).
        TabSwitcher {
            id: tabs
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            orientation: "horizontal"; width: parent.width
            // The clock alone, and one button where the tabs
            // were. The tabs come back once a timer, an alarm or the
            // stopwatch is showing, so the way back to the clock is there.
            visible: root._mode !== "clock"
            stackFallback: true   // all four labels at 1366x768, under their icons
            currentPage: root._mode
            model: [
                { key: "clock",     icon: "󰥔", label: "Clock"     },
                { key: "timer",     icon: "󱎫", label: "Timer"     },
                { key: "alarm",     icon: "󰀠", label: "Alarm"     },
                { key: "stopwatch", icon: "󰔚", label: "Stopwatch" }
            ]
            onPageChanged: function(key) { root._mode = key }
        }

        Loader {
            active: root._mode === "clock"
            anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: tabs.verticalCenter }
            sourceComponent: RimePressable {
                id: timersBtn
                objectName: "clockTimersButton"
                width: timersText.implicitWidth + 2 * theme.px(14)
                height: tabs.height - theme.px(8)
                radius: height / 2
                Accessible.name: "Timer & alarms"
                onActivated: root._mode = "timer"
                Rectangle { anchors.fill: parent; radius: parent.radius; color: timersBtn.tint(Theme.surfaceOverlay) }
                Text {
                    id: timersText
                    anchors.centerIn: parent
                    text: "󱎫  Timer & alarms"
                    font.pixelSize: theme.typeCaption; font.weight: Font.Medium
                    color: Theme.textSecondary
                }
                RimeFocusRing { target: timersBtn }
            }
        }

        // ── CLOCK ─────────────────────────────────────────────────────────────
        Item {
            anchors { left: parent.left; right: parent.right; top: parent.top; bottom: tabs.top }
            visible: root._mode === "clock"

            Row {
                anchors.centerIn: parent
                spacing: 10

                // HH stacked above MM with diagonal offset
                Item {
                    anchors.verticalCenter: parent.verticalCenter
                    // Width fits both texts plus the one-char offset
                    readonly property int charOffset: 40
                    width:  hhText.implicitWidth + charOffset
                    height: hhText.implicitHeight + mmText.implicitHeight - 8

                    Text {
                        id: hhText
                        anchors.left: parent.left
                        anchors.top:  parent.top
                        text: ClockTimers._hStr
                        font.pixelSize: theme.fs(72); font.weight: Font.Bold
                        font.family: "JetBrains Mono"; font.letterSpacing: -4
                        color: Theme.text
                    }
                    Text {
                        id: mmText
                        anchors.left: parent.left
                        anchors.leftMargin: parent.charOffset
                        anchors.top:  hhText.bottom
                        anchors.topMargin: -8
                        text: ClockTimers._mStr
                        font.pixelSize: theme.fs(72); font.weight: Font.Bold
                        font.family: "JetBrains Mono"; font.letterSpacing: -4
                        color: Theme.active
                    }
                }

                // Seconds — vertically centered beside the stack, and a
                // 12-hour clock's AM/PM under them.
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    Text {
                        text: ClockTimers._sec
                        font.pixelSize: theme.fs(22); font.weight: Font.Medium
                        font.family: "JetBrains Mono"
                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.45)
                    }
                    Text {
                        visible: ClockTimers._mer !== ""
                        text: ClockTimers._mer
                        font.pixelSize: theme.fs(14); font.weight: Font.Bold
                        font.family: "JetBrains Mono"
                        color: Theme.active
                    }
                }
            }
        }

        // ── TIMER ─────────────────────────────────────────────────────────────
        Item {
            anchors { left: parent.left; right: parent.right; top: parent.top; bottom: tabs.top }
            visible: root._mode === "timer"

            // "+" / "x" toggle — top-right corner
            RimePressable {
                id: addTimerBtn
                anchors { top: parent.top; right: parent.right; topMargin: 8; rightMargin: 8 }
                width: 24; height: 24; radius: 7; hitMargin: 4
                Accessible.checkable: true
                Accessible.checked: root._addTimerOpen
                Accessible.name: "Add timer"
                onActivated: root._addTimerOpen = !root._addTimerOpen

                Rectangle {
                    anchors.fill: parent; radius: parent.radius
                    color: addTimerBtn.hovered
                           ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.15)
                           : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)
                    border.color: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.2); border.width: 1
                    Behavior on color { MotionColor {} }
                    Text {
                        anchors.centerIn: parent
                        text: root._addTimerOpen ? "x" : "+"
                        font.pixelSize: theme.fs(14); color: Theme.active
                    }
                }
                RimeFocusRing { target: addTimerBtn }
            }

            Column {
                anchors.centerIn: parent; spacing: 10

                // ── Ring — hidden while add-timer panel is open ────────────────
                Item {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 100; height: 100
                    visible: !root._addTimerOpen

                    Canvas {
                        id: timerCanvas
                        anchors.fill: parent
                        onPaint: {
                            var ctx = getContext("2d")
                            ctx.clearRect(0, 0, width, height)
                            var cx = width/2, cy = height/2, r = 44
                            ctx.beginPath(); ctx.arc(cx, cy, r, 0, Math.PI*2)
                            ctx.strokeStyle = Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
                            ctx.lineWidth = 5; ctx.stroke()
                            var p = ClockTimers._timerProgress()
                            if (p > 0) {
                                ctx.beginPath()
                                ctx.arc(cx, cy, r, -Math.PI/2, -Math.PI/2 + Math.PI*2*p)
                                ctx.strokeStyle = Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.85)
                                ctx.lineWidth = 5; ctx.lineCap = "round"; ctx.stroke()
                            }
                        }
                        Connections {
                            target: Theme
                            function onActiveChanged() { timerCanvas.requestPaint() }
                        }
                        // Only while the ring is there to be seen.
                        Connections {
                            target: ClockTimers
                            enabled: root._mode === "timer"
                            function on_TimerLeftChanged() { timerCanvas.requestPaint() }
                        }
                    }

                    Column {
                        anchors.centerIn: parent; spacing: 1
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: ClockTimers._timerDisplay()
                            font.pixelSize: ClockTimers._timerLeft >= 3600 ? 16 : 22
                            font.weight: Font.Bold; font.family: "JetBrains Mono"
                            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.9)
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "remaining"; font.pixelSize: theme.fs(8)
                            color: Theme.textTertiary
                        }
                    }
                }

                // ── Presets — hidden while add-timer panel is open ─────────────
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 5
                    visible: !root._addTimerOpen && !ClockTimers._timerRunning
                    Repeater {
                        model: [5, 10, 15, 30]
                        delegate: RimePressable {
                            id: presetBtn
                            required property int modelData
                            required property int index
                            width: 36; height: 22; radius: 6; hitMargin: 5
                            Accessible.name: "Set timer to " + (modelData < 60 ? modelData + " minutes" : "1 hour")
                            onActivated: {
                                ClockTimers._timerTotal   = modelData * 60
                                ClockTimers._timerLeft    = modelData * 60
                                ClockTimers._timerRunning = false
                                ClockTimers._timerFired   = false
                                ClockTimers._syncState()
                                timerCanvas.requestPaint()
                            }
                            Rectangle {
                                anchors.fill: parent; radius: parent.radius
                                color: presetBtn.hovered ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b,0.1) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.05)
                                border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1); border.width: 1
                                Behavior on color { MotionColor {} }
                            }
                            Text {
                                anchors.centerIn: parent
                                text: modelData < 60 ? modelData+"m" : "1h"
                                font.pixelSize: theme.fs(9); font.family: "JetBrains Mono"; font.weight: Font.Bold
                                color: Theme.textSecondary
                            }
                            RimeFocusRing { target: presetBtn }
                        }
                    }
                }

                // ── Custom duration — visible only when add-timer panel is open
                Item {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: root._addTimerOpen
                    width:  _timerInputCol.implicitWidth
                    height: _timerInputCol.implicitHeight

                    Column {
                        id: _timerInputCol
                        anchors.centerIn: parent
                        spacing: 10

                        TimeInput {
                            id: timerTimeInput
                            anchors.horizontalCenter: parent.horizontalCenter
                            minuteStep: 1
                        }

                        RimePressable {
                            id: setTimerBtn
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 58; height: 26; radius: 8; hitMargin: 3
                            Accessible.name: "Set timer"
                            onActivated: {
                                // Read first: closing the panel hides this button,
                                // and a hidden item has already lost its focus.
                                const byKey = setTimerBtn.focusVisible
                                var total = timerTimeInput.hours * 3600
                                          + timerTimeInput.minutes * 60
                                root._addTimerOpen = false
                                if (total > 0) {
                                    ClockTimers._timerTotal   = total
                                    ClockTimers._timerLeft    = total
                                    ClockTimers._timerRunning = false
                                    ClockTimers._timerFired   = false
                                    ClockTimers._syncState()
                                    timerCanvas.requestPaint()
                                }
                                if (byKey) addTimerBtn.forceActiveFocus()
                            }
                            Rectangle {
                                anchors.fill: parent; radius: parent.radius
                                color: setTimerBtn.hovered
                                       ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b,0.18)
                                       : Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b,0.1)
                                border.color: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b,0.25); border.width: 1
                                Behavior on color { MotionColor {} }
                            }
                            Text {
                                anchors.centerIn: parent; text: "Set Timer"
                                font.pixelSize: theme.fs(11); font.weight: Font.Medium
                                color: Theme.active
                            }
                            RimeFocusRing { target: setTimerBtn }
                        }
                    }
                }

                // ── Start / Pause + Reset ─────────────────────
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 6
                    visible: !root._addTimerOpen

                    // Start / Pause
                    RimePressable {
                        id: timerStartBtn
                        width: 58; height: 26; radius: 8; hitMargin: 3
                        Accessible.name: ClockTimers._timerRunning ? "Pause timer" : "Start timer"
                        onActivated: {
                            ClockTimers._timerRunning = !ClockTimers._timerRunning
                            ClockTimers._timerStarted = true
                            ClockTimers._timerFired   = false
                            ClockTimers._syncState()
                        }
                        Rectangle {
                            anchors.fill: parent; radius: parent.radius
                            color: timerStartBtn.hovered
                                   ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b,0.2)
                                   : Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b,0.12)
                            border.color: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b,0.22); border.width: 1
                            Behavior on color { MotionColor {} }
                        }
                        Text {
                            anchors.centerIn: parent
                            text: ClockTimers._timerRunning ? "Pause" : "Start"
                            font.pixelSize: theme.fs(10); font.weight: Font.Medium
                            color: Theme.active
                        }
                        RimeFocusRing { target: timerStartBtn }
                    }

                    // Reset
                    RimePressable {
                        id: timerResetBtn
                        width: 58; height: 26; radius: 8; hitMargin: 3
                        Accessible.name: "Reset timer"
                        onActivated: {
                            ClockTimers._timerLeft    = ClockTimers._timerTotal
                            ClockTimers._timerRunning = false
                            ClockTimers._timerFired   = false
                            ClockTimers._timerStarted = false
                            ClockTimers._syncState()
                            timerCanvas.requestPaint()
                        }
                        Rectangle {
                            anchors.fill: parent; radius: parent.radius
                            color: timerResetBtn.hovered
                                   ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                                   : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.05)
                            border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1); border.width: 1
                            Behavior on color { MotionColor {} }
                        }
                        Text {
                            anchors.centerIn: parent; text: "Reset"
                            font.pixelSize: theme.fs(10); font.weight: Font.Medium
                            color: Theme.textSecondary
                        }
                        RimeFocusRing { target: timerResetBtn }
                    }
                }
            }
        }

        // ── ALARM ─────────────────────────────────────────────────────────────
        Item {
            anchors { left: parent.left; right: parent.right; top: parent.top; bottom: tabs.top }
            visible: root._mode === "alarm"
            clip: true

            Item {
                anchors { fill: parent; margins: 10 }

                // ── Header — Item, not Row, so right-anchor on + button works ──
                Item {
                    id: alarmHeader
                    anchors { left: parent.left; right: parent.right; top: parent.top }
                    height: 28

                    Text {
                        anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                        text: "Alarms"; font.pixelSize: theme.fs(12); font.weight: Font.DemiBold
                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.7)
                    }

                    RimePressable {
                        id: addAlarmBtn
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        width: 24; height: 24; radius: 7; hitMargin: 4
                        Accessible.checkable: true
                        Accessible.checked: root._addOpen
                        Accessible.name: "Add alarm"
                        onActivated: {
                            var opening = !root._addOpen
                            root._addOpen = opening
                            if (opening) {
                                // Snap to next nearest 5-min mark from now
                                var d = new Date()
                                var totalMins = d.getHours() * 60 + d.getMinutes() + 1
                                var snapped   = Math.ceil(totalMins / 5) * 5
                                var h = Math.floor(snapped / 60) % 24
                                var m = snapped % 60
                                root._addHour   = h
                                root._addMinute = m
                                alarmTimeInput.initialize(h, m)
                            }
                        }

                        Rectangle {
                            anchors.fill: parent; radius: parent.radius
                            color: addAlarmBtn.hovered
                                   ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b,0.15)
                                   : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)
                            border.color: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b,0.2); border.width: 1
                            Behavior on color { MotionColor {} }
                            Text {
                                anchors.centerIn: parent
                                text: root._addOpen ? "✕" : "+"
                                font.pixelSize: theme.fs(14); color: Theme.active
                            }
                        }
                        RimeFocusRing { target: addAlarmBtn }
                    }
                }

                // ── Add alarm panel ────────────────────────────────────────────
                Rectangle {
                    id: addPanel
                    anchors { left: parent.left; right: parent.right; top: alarmHeader.bottom; topMargin: 6 }
                    height:  root._addOpen ? 140 : 0
                    clip:    true
                    color:   Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.05)
                    radius:  8
                    border.color: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b,0.1); border.width: 1
                    opacity: root._addOpen ? 1 : 0
                    // Collapsed is not gone: at height 0 its spin boxes and Set
                    // were still Tab stops, invisible ones. Hidden once closed.
                    visible: root._addOpen || height > 0
                    Behavior on height  { MotionMove { role: "surfaceEnterSmall" } }
                    Behavior on opacity { MotionFade {} }

                    Column {
                        anchors.centerIn: parent
                        spacing: 10

                        TimeInput {
                            id: alarmTimeInput
                            anchors.horizontalCenter: parent.horizontalCenter
                            minuteStep: 1
                        }

                        RimePressable {
                            id: setAlarmBtn
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 58; height: 26; radius: 8; hitMargin: 3
                            Accessible.name: "Set alarm"
                            onActivated: {
                                const byKey = setAlarmBtn.focusVisible   // read before the panel closes
                                root._addHour   = alarmTimeInput.hours
                                root._addMinute = alarmTimeInput.minutes
                                ClockTimers._addAlarm(root._addHour, root._addMinute)
                                root._addOpen = false
                                if (byKey) addAlarmBtn.forceActiveFocus()
                            }
                            Rectangle {
                                anchors.fill: parent; radius: parent.radius
                                color: setAlarmBtn.hovered
                                       ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b,0.18)
                                       : Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b,0.1)
                                border.color: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b,0.25); border.width: 1
                                Behavior on color { MotionColor {} }
                            }
                            Text {
                                anchors.centerIn: parent; text: "Set Alarm"
                                font.pixelSize: theme.fs(11); font.weight: Font.Medium
                                color: Theme.active
                            }
                            RimeFocusRing { target: setAlarmBtn }
                        }
                    }
                }

                // ── Alarm list ─────────────────────────────────────────────────
                ListView {
                    id: alarmList
                    anchors {
                        left: parent.left; right: parent.right
                        top: addPanel.bottom; topMargin: 6
                        bottom: parent.bottom
                    }
                    model: ClockTimers._alarms
                    clip: true; spacing: 4
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        function focusToggle() { toggleBtn.forceActiveFocus() }
                        width: alarmList.width; height: 36; radius: 8
                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.04)
                        border.color: modelData.enabled
                                      ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b,0.15)
                                      : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.07)
                        border.width: 1

                        // Time label
                        Text {
                            anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                            text: ClockTimers._zp(modelData.hour) + ":" + ClockTimers._zp(modelData.minute)
                            font.pixelSize: theme.fs(15); font.weight: Font.Bold; font.family: "JetBrains Mono"
                            color: modelData.enabled
                                   ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.9)
                                   : Theme.textTertiary
                        }

                        // Toggle
                        RimePressable {
                            id: toggleBtn
                            anchors { right: deleteBtn.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
                            width: 28; height: 18; radius: 9; hitMargin: 7
                            Accessible.checkable: true
                            Accessible.checked: modelData.enabled
                            Accessible.name: "Alarm " + ClockTimers._zp(modelData.hour) + ":" + ClockTimers._zp(modelData.minute)
                            onActivated: {
                                if (toggleBtn.focusVisible) root._refocusAlarm(modelData.id)
                                ClockTimers._toggleAlarm(modelData.id)
                            }
                            Rectangle {
                                anchors.fill: parent; radius: parent.radius
                                color: modelData.enabled
                                       ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b,0.25)
                                       : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                                Behavior on color { MotionColor { role: "state" } }
                                Rectangle {
                                    width: 12; height: 12; radius: 6
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: modelData.enabled ? parent.width - width - 3 : 3
                                    color: modelData.enabled ? Theme.active : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.3)
                                    Behavior on x     { MotionMove { curve: Motion.fastSpatial } }
                                    Behavior on color { MotionColor { role: "state" } }
                                }
                            }
                            RimeFocusRing { target: toggleBtn }
                        }

                        // Delete
                        RimePressable {
                            id: deleteBtn
                            anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                            width: 22; height: 22; radius: 6; hitMargin: 5
                            Accessible.name: "Delete alarm " + ClockTimers._zp(modelData.hour) + ":" + ClockTimers._zp(modelData.minute)
                            // Focus first: this row is destroyed by the delete.
                            onActivated: {
                                if (deleteBtn.focusVisible) addAlarmBtn.forceActiveFocus()
                                ClockTimers._deleteAlarm(modelData.id)
                            }
                            Rectangle {
                                anchors.fill: parent; radius: parent.radius
                                color: deleteBtn.hovered ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b,0.18) : "transparent"
                                Behavior on color { MotionColor {} }
                            }
                            Text { anchors.centerIn: parent; text: "✕"; font.pixelSize: theme.fs(10); color: Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b,0.6) }
                            RimeFocusRing { target: deleteBtn }
                        }
                    }

                    // The shared empty state (UI/UX Phase 17 review), in desktop
                    // words: it said "Tap + to add one" on a machine with no touch
                    // screen, in the tertiary role that roles.js reserves for
                    // placeholders, never information.
                    EmptyState {
                        anchors.centerIn: parent
                        width: parent.width * 0.8
                        visible: ClockTimers._alarms.length === 0 && !root._addOpen
                        title: "No alarms set"
                        hint: "Add one with the + button."
                    }
                }
            }
        }

        // ── STOPWATCH ─────────────────────────────────────────────────────────
        Item {
            anchors { left: parent.left; right: parent.right; top: parent.top; bottom: tabs.top }
            visible: root._mode === "stopwatch"

            Column {
                anchors.centerIn: parent; spacing: 12

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: ClockTimers._swDisplay()
                    font.pixelSize: theme.fs(52); font.weight: Font.Bold
                    font.family: "JetBrains Mono"; font.letterSpacing: -1
                    color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.9)
                }

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 6

                    // Start / Stop
                    RimePressable {
                        id: swStartBtn
                        width: 58; height: 26; radius: 8; hitMargin: 3
                        Accessible.name: ClockTimers._swRunning ? "Stop stopwatch" : "Start stopwatch"
                        onActivated: { ClockTimers._swRunning = !ClockTimers._swRunning; ClockTimers._swStarted = true; ClockTimers._syncState() }
                        Rectangle {
                            anchors.fill: parent; radius: parent.radius
                            color: swStartBtn.hovered
                                   ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b,0.2)
                                   : Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b,0.12)
                            border.color: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b,0.22); border.width: 1
                            Behavior on color { MotionColor {} }
                        }
                        Text {
                            anchors.centerIn: parent
                            text: ClockTimers._swRunning ? "Stop" : "Start"
                            font.pixelSize: theme.fs(10); font.weight: Font.Medium
                            color: Theme.active
                        }
                        RimeFocusRing { target: swStartBtn }
                    }
                    // Reset
                    RimePressable {
                        id: swResetBtn
                        width: 58; height: 26; radius: 8; hitMargin: 3
                        Accessible.name: "Reset stopwatch"
                        onActivated: { ClockTimers._swMs = 0; ClockTimers._swRunning = false; ClockTimers._swStarted = false; ClockTimers._syncState() }
                        Rectangle {
                            anchors.fill: parent; radius: parent.radius
                            color: swResetBtn.hovered
                                   ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                                   : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.05)
                            border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1); border.width: 1
                            Behavior on color { MotionColor {} }
                        }
                        Text {
                            anchors.centerIn: parent; text: "Reset"
                            font.pixelSize: theme.fs(10); font.weight: Font.Medium
                            color: Theme.textSecondary
                        }
                        RimeFocusRing { target: swResetBtn }
                    }
                }
            }
        }
    }
}
