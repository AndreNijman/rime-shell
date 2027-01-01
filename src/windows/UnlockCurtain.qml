import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import "../"
import "../services/"
import "../bar/plates.js" as Plates
import "lockpour.js" as Pour

// ─────────────────────────────────────────────────────────────────────────────
// UnlockCurtain — the unlock's motion, played over a desktop that already
// takes input.
//
// A correct password releases the session lock at once (Lockscreen.release());
// until 2026-12 the lock surface played its exit first and held every key and
// click for 640 ms. The exit now plays here instead: the arrival's pour run
// backwards (lockpour.js, the same timeline the lock surface runs forwards) —
// the clock and the card leave, the shade lifts and draws back into the notch —
// over the live desktop, which shows wherever the shade no longer is.
//
// Per output, on the Overlay layer, mapped as the lock engages and hidden
// behind the lock surface from then on, holding the lock's own look: the
// blurred backdrop with the clock and the card (an empty field: the password
// is gone by the time this is seen). A surface the compositor no longer shows
// gets no frame callbacks and stops drawing (measured: a lock-occluded overlay
// stopped swapping 100 ms after the lock engaged and swapped again 4 ms after
// the unlock), so the last frame it drew before the lock covered it is what
// the compositor shows in the first frame after the release. That is why it
// holds the lock's final look the whole time and starts moving only after the
// release, from its first frame drawn after it (measured in labwc: 107-223 ms
// after the release; a timeline started at the release lost that much of its
// start, the clock and the card jumping half-faded).
//
// Presentation only: it takes no input (an empty mask) and no keyboard focus,
// so clicks and keys reach the windows under it while it plays. It maps only
// once the compositor has engaged the lock (LockState.curtainArmed), so it
// never covers a desktop that was not locked, and it moves only after a
// successful authentication has released the lock. The curtain comes down
// when every output's retrace has finished (LockState.retraceEnded).
// ─────────────────────────────────────────────────────────────────────────────
Variants {
    model: Quickshell.screens

    PanelWindow {
        id: win
        required property var modelData
        screen: modelData

        anchors { top: true; left: true; right: true; bottom: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        color: "transparent"
        mask: Region {}

        readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForScreen(win.screen) }

        visible: LockState.curtainArmed
        // 0 while locked (the lock's look), 1 when the desktop is all there is.
        property real leave: 0
        onVisibleChanged: if (visible) { leaveAnim.stop(); win.leave = 0 }

        readonly property bool _still: Motion.reduced || Motion.hero <= 0
        readonly property real _t: 1 - win.leave
        readonly property real _shadeW: Pour.shadeW(Motion, win._still, win._t)
        readonly property real _shadeH: Pour.shadeH(Motion, win._still, win._t)
        readonly property real _shadeAlpha: win._still ? win._t : 1
        readonly property real _notchInk: Pour.notchInk(Motion, win._still, win._shadeW, win._shadeH)
        readonly property real _clock: Pour.clock(Motion, win._still, win._t)
        readonly property real _card: Pour.card(Motion, win._still, win._t)
        readonly property real _sw: theme.cNotchMinWidth + (win.width - theme.cNotchMinWidth) * win._shadeW
        readonly property real _sh: theme.notchHeight + (win.height - theme.notchHeight) * win._shadeH
        readonly property real _sr: (theme.notchBottom + (theme.px(64) - theme.notchBottom) * win._shadeW)
                                    * (1 - win._shadeH)
        readonly property real _drift: win._still ? 0 : theme.px(90) * (1 - win._shadeH)

        // ── The release starts the retrace, from the first frame drawn ──────
        // An unchanged scene draws no frame, so the release changes it by a
        // step nobody can see (`_kick`, 0.1 % of the timeline) to ask for
        // one, and the timeline starts when that frame has been drawn. A
        // compositor that never lets it draw still gets its retrace after
        // 250 ms (the arrival's own guard, Lockscreen.qml).
        readonly property real _kick: 0.001
        property bool _pending: false
        Connections {
            target: LockState
            function onLockedChanged() {
                if (!LockState.locked && LockState.curtain) {
                    win._began()
                    win._pending = true
                    win._releasedAt = Date.now()
                    win.leave = win._kick
                    startGuard.restart()
                } else if (LockState.locked) {
                    // Locked again mid-retrace: the lock's look again, for the
                    // next unlock.
                    win._pending = false
                    startGuard.stop()
                    leaveAnim.stop()
                    win.leave = 0
                    win._ended()
                }
            }
            // A lock asked for while this is still retracing: out of the way
            // before the lock takes its picture of the desktop (LockCapture).
            function onLockStarting() {
                if (win._pending || leaveAnim.running) {
                    win._pending = false
                    startGuard.stop()
                    leaveAnim.stop()
                    win.leave = 1
                    win._ended()
                }
            }
        }
        // This output's retrace, counted in LockState so that the shared
        // curtain comes down when the LAST output has finished, not the first.
        property bool _counted: false
        function _began() {
            if (win._counted) return
            win._counted = true
            LockState.retraceBegan()
        }
        function _ended() {
            if (!win._counted) return
            win._counted = false
            LockState.retraceEnded()
        }
        // An output unplugged mid-retrace must not hold the others' curtain up.
        Component.onDestruction: win._ended()
        Connections {
            target: win._pending ? content.Window.window : null
            ignoreUnknownSignals: true
            function onFrameSwapped() { win._start() }
        }
        Timer { id: startGuard; interval: 250; onTriggered: win._start() }
        function _start() {
            if (!win._pending) return
            win._pending = false
            startGuard.stop()
            leaveAnim.restart()
        }
        // RIME_PACING_LOG: the retrace's own frames, as the lock's arrival
        // logs its own (Lockscreen.qml): how long after the release it could
        // start, how many frames, and the worst gap.
        property var _pace: ({ n: 0, worst: 0, last: 0, t0: 0, start: 0 })
        property real _releasedAt: 0
        Connections {
            target: (Motion.pacingLog && leaveAnim.running) ? content.Window.window : null
            ignoreUnknownSignals: true
            function onFrameSwapped() {
                const now = Date.now(), p = win._pace
                if (p.last > 0) p.worst = Math.max(p.worst, now - p.last)
                p.last = now; p.n += 1
            }
        }
        Connections {
            target: Motion.pacingLog ? leaveAnim : null
            function onRunningChanged() {
                if (leaveAnim.running) {
                    win._pace = { n: 0, worst: 0, last: 0, t0: Date.now(), start: Date.now() - win._releasedAt }
                    return
                }
                const p = win._pace
                console.info("Rime pacing: unlock retrace started " + p.start + "ms after the release, frames="
                             + p.n + " worst=" + p.worst + "ms over " + (Date.now() - p.t0) + "ms")
            }
        }
        NumberAnimation {
            id: leaveAnim
            target: win; property: "leave"; from: win._kick; to: 1
            // The arrival's own time, so the unlock is the arrival reversed.
            // Under Reduce Motion the shade, the clock and the card fade.
            duration: win._still ? Motion.fadeIn : Motion.hero
            easing.type: Easing.Linear
            onFinished: win._ended()
        }

        Item {
            id: content
            anchors.fill: parent

            // What the lock surface draws as its backdrop (Lockscreen.qml's
            // wallImg): the lock background when one is set, else the
            // desktop wallpaper. Asynchronous: this window exists (unmapped)
            // from startup, so the image is decoded long before any lock, off
            // the GUI thread, and the lock surface finds it warm.
            Image {
                id: wallImg
                anchors.fill: parent
                source: {
                    const o = SettingsService.lockBackground
                    if (o && o !== "") return o.startsWith("/") ? "file://" + o : o
                    return WallpaperService.currentWall !== "" ? "file://" + WallpaperService.currentWall : ""
                }
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: true
                visible: false
            }

            // The desktop under the shade darkens as the shade covers it, as
            // the lock's picture of it does on the way in (the picture also
            // sank 6 %; a live desktop cannot be scaled from here).
            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(0, 0, 0, 1)
                opacity: win._still ? 0 : 0.5 * win._shadeH
            }

            // The shade's edge throws a shadow on what it is falling over.
            Rectangle {
                visible: !win._still && win._shadeH < 0.999
                x: (win.width - win._sw) / 2
                y: win._sh - theme.px(8)
                width: win._sw
                height: theme.px(72)
                opacity: 0.55 * Math.min(1, win._shadeH * 6)
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.6) }
                    GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0) }
                }
            }

            // The shade: the lock's backdrop (Lockscreen.qml's `shade`).
            Item {
                id: shade
                anchors.fill: parent
                visible: false
                layer.enabled: true
                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        orientation: Gradient.Vertical
                        GradientStop { position: 0.0; color: Qt.darker(Theme.background, 1.15) }
                        GradientStop { position: 1.0; color: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 1.0) }
                    }
                }
                MultiEffect {
                    anchors.fill: parent
                    source:       wallImg
                    visible:      wallImg.status === Image.Ready
                    blurEnabled:  true
                    blur:         1.0
                    blurMax:      48
                    // As on the lock surface: with the default padding the
                    // blur fades out over the outer ~48 px against transparent
                    // pixels off the screen, and the gradient under it shows
                    // through as a light frame (bright with a light accent).
                    autoPaddingEnabled: false
                    brightness:  -0.30
                    saturation:  -0.10
                }
                Rectangle {
                    anchors.fill: parent
                    color: Qt.rgba(0, 0, 0, 0.35)
                }
            }
            Item {
                id: shadeMask
                anchors.fill: parent
                visible: false
                layer.enabled: true
                Rectangle {
                    x: (win.width - win._sw) / 2
                    y: -win._sr + win._drift
                    width: win._sw
                    height: win._sh + win._sr
                    radius: win._sr
                    color: Theme.background
                    antialiasing: true
                }
            }
            MultiEffect {
                anchors.fill: parent
                source:      shade
                opacity:     win._shadeAlpha
                maskEnabled: true
                maskSource:  shadeMask
                transform: Translate { y: -win._drift }
            }
            Rectangle {
                visible: win._notchInk > 0.001
                x: (win.width - win._sw) / 2
                y: -win._sr
                width: win._sw
                height: win._sh + win._sr
                radius: win._sr
                color: Theme.background
                opacity: win._notchInk * win._shadeAlpha
                antialiasing: true
            }

            // ── Drift top plate bar (mirrors Lockscreen) ─────────────
            readonly property bool _driftLock: SettingsService.lockStyle === "drift"
            readonly property var _driftStyle: Plates.style("drift")
            readonly property real _driftTopH: theme.px(38)
            readonly property var _driftTop: Plates.layout(
                _driftStyle,
                parent.width / 2,
                theme.px(190),
                0, 0,
                theme.scale
            )
            Shape {
                anchors.fill: parent
                visible: parent._driftLock
                opacity: win._clock
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    fillColor: Theme.fixedBlack
                    strokeWidth: 0
                    PathSvg {
                        path: {
                            const g = card.parent._driftTop
                            let d = ""
                            for (const p of g.plates)
                                d += Plates.path(p, 0, card.parent._driftTopH, card.parent._driftTopH, theme.px(12), 0)
                            return d
                        }
                    }
                }
            }
            Row {
                visible: parent._driftLock
                anchors.horizontalCenter: parent.horizontalCenter
                y: (parent._driftTopH - height) / 2
                spacing: theme.px(10)
                opacity: win._clock
                Text {
                    text: Time.format("ddd d MMM")
                    color: Theme.textSecondary
                    font.family: Theme.fontUi
                    font.pixelSize: theme.fs(13)
                    font.weight: Font.Normal
                }
                Text {
                    text: "Locked"
                    color: Theme.textPrimary
                    font.family: Theme.fontUi
                    font.pixelSize: theme.fs(13)
                    font.weight: Font.DemiBold
                }
            }

            // ── The lock's clock and card, as the lock surface lays them out ──
            Column {
                anchors.horizontalCenter: parent.horizontalCenter
                y: parent._driftLock ? Math.round(parent.height * 0.22) : Math.max(theme.px(24), card.y - height - theme.px(56))
                spacing: theme.px(4)
                opacity: win._clock
                transform: Translate { y: (1 - win._clock) * -Motion.travel(theme.px(28)) }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: theme.px(10)
                    Text {
                        id: bigTime
                        text:               Time.clock(false, false)
                        color:              Theme.text
                        font.family:        Theme.fontUi
                        font.features:      ({ "tnum": 1 })
                        font.pixelSize:     theme.fs(136)
                        font.weight:        Font.Bold
                        font.letterSpacing: theme.px(-3)
                    }
                    Text {
                        visible:        Time.meridiem !== ""
                        text:           Time.meridiem
                        color:          Theme.subtext
                        font.family:    Theme.fontUi
                        font.pixelSize: theme.fs(28)
                        font.weight:    Font.DemiBold
                        anchors.baseline: bigTime.baseline
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text:           Time.format("dddd, d MMMM")
                    color:          Theme.textSecondary
                    font.family:    Theme.fontUi
                    font.pixelSize: theme.fs(21)
                    font.weight:    Font.Medium
                }
            }

            // ── Drift bottom auth dock (mirrors Lockscreen) ──────────
            readonly property real _dockH: theme.px(142)
            readonly property var _dockGroup: Plates.layout(
                _driftStyle,
                parent.width / 2,
                theme.px(404),
                0, 0,
                theme.scale
            )
            Item {
                anchors.fill: parent
                visible: parent._driftLock
                opacity: win._card
                transform: [
                    Scale { origin.x: parent.width / 2; origin.y: parent.height / 2; yScale: -1 }
                ]
                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        fillColor: Theme.fixedBlack
                        strokeWidth: 0
                        PathSvg {
                            path: {
                                const g = card.parent._dockGroup
                                let d = ""
                                for (const p of g.plates)
                                    d += Plates.path(p, 0, card.parent._dockH, card.parent._dockH, theme.px(22), 0)
                                return d
                            }
                        }
                    }
                }
            }
            Column {
                id: card
                anchors.horizontalCenter: parent.horizontalCenter
                y: parent._driftLock
                    ? parent.height - height - theme.px(22)
                    : Math.round((parent.height - height) / 2 + theme.px(90))
                spacing: theme.px(12)
                opacity: win._card
                scale: Motion.reduced ? 1 : 0.97 + 0.03 * win._card
                transform: Translate { y: (1 - win._card) * Motion.travel(theme.px(28)) }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: theme.px(10)
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width:  theme.px(32)
                        height: width
                        radius: width / 2
                        color:  Qt.rgba(Theme.surfaceSelected.r, Theme.surfaceSelected.g, Theme.surfaceSelected.b, 0.85)
                        border.width: 1
                        border.color: Theme.outlineSoft
                        Text {
                            anchors.centerIn: parent
                            text: ((Quickshell.env("USER") || "L")[0]).toUpperCase()
                            color: Theme.text
                            font.family: Theme.fontUi
                            font.pixelSize: theme.fs(14)
                            font.weight: Font.Bold
                        }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text:           Quickshell.env("USER") || "Locked"
                        color:          Theme.text
                        font.family:    Theme.fontUi
                        font.pixelSize: theme.fs(19)
                        font.weight:    Font.DemiBold
                    }
                }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width:  theme.px(360)
                    height: theme.px(54)
                    radius: height / 2
                    color:  Qt.rgba(Theme.surfaceRaised.r, Theme.surfaceRaised.g, Theme.surfaceRaised.b, 0.72)
                    border.width: 2
                    border.color: Theme.active
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left:           parent.left
                        anchors.leftMargin:     theme.px(20)
                        text:  "󰌾"
                        color: Theme.text
                        font.family:    "JetBrainsMono Nerd Font"
                        font.pixelSize: theme.fs(18)
                    }
                }
                // Fixed-height spacer matching Lockscreen's status line so the
                // unlock handover never jumps even when Caps Lock was on.
                Item {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 1
                    height: theme.px(22)
                }
            }
        }
    }
}
