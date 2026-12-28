import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam
import "../"
import "../services"
import "../components/auth"
import "gestures.js" as Gestures

// ─────────────────────────────────────────────────────────────────────────────
// MobileLock — the session lock, for a thumb.
//
// The same lock as windows/Lockscreen.qml, and the same rules
// (tests/check-lock-writes.sh holds both to them): LockState.lock() is the only
// way in, a PAM success in here the only way out, and the hint logind gets
// follows what the compositor acknowledged. What differs is the front: a PIN
// pad, or the letters, drawn in the lock's own surface. The keyboard an app
// gets (MobileKeyboard) is not used, so nothing typed here leaves this process.
// ─────────────────────────────────────────────────────────────────────────────
WlSessionLock {
    id: sessionLock

    locked: LockState.locked
    onSecureStateChanged: {
        LockedHintService.setLocked(sessionLock.secure || LockFileService.sticky)
        LockState.lockSecure = sessionLock.secure
    }
    Component.onCompleted: {
        LockKeeper.start()
        LockedHintService.setLocked(sessionLock.secure || LockFileService.sticky)
    }

    // Called ONLY from PAM's success. Off this call stack: the surface it was
    // called from goes away with the lock.
    function release() {
        if (!LockState.locked || LockState.unlocking) return
        LockState.unlocking = true
        sessionLock._release.restart()
    }
    property Timer _release: Timer {
        interval: 0
        onTriggered: {
            // A lock asked for since the password cancelled the release.
            if (!LockState.unlocking) return
            LockState.unlocking = false
            LockState.locked = false
            LockState.retraceEnded()        // no curtain here to end it
        }
    }

    // ── Wrong guesses ───────────────────────────────────────────────────────
    // A PIN is short, so after five in a row each further pair waits twice as
    // long. Kept with the lock, not its surface: turning the screen off and on
    // does not start the count again.
    property int fails: 0
    property real waitUntil: 0
    property int waiting: 0             // seconds left
    function failed() {
        sessionLock.fails += 1
        const s = Gestures.lockoutSeconds(sessionLock.fails)
        if (s === 0) return
        sessionLock.waitUntil = Date.now() + s * 1000
        sessionLock.waiting = s
    }
    property Timer _wait: Timer {
        interval: 500; repeat: true
        running: sessionLock.waiting > 0
        onTriggered: sessionLock.waiting = Math.max(0, Math.ceil((sessionLock.waitUntil - Date.now()) / 1000))
    }

    // PIN pad or letters, as last used.
    property bool letters: false
    function useLetters(on) {
        sessionLock.letters = on
        sessionLock._prefs.setText(JSON.stringify({ lockLetters: on }) + "\n")
    }
    property FileView _prefs: FileView {
        path: Quickshell.env("HOME") + "/.config/rime-shell/src/user_data/mobile.json"
        printErrors: false
        onLoaded: { try { sessionLock.letters = JSON.parse(text()).lockLetters === true } catch (e) { console.warn("rime-mobile: mobile.json: " + e) } }
    }

    WlSessionLockSurface {
        id: surface
        readonly property ThemeSet theme: Phone.theme
        // Opaque from its first frame.
        color: Theme.background

        // 0 the clock and what has arrived, 1 the way in. A swipe up, or a tap.
        readonly property real asked: Math.max(0, Math.min(1, ask.value))
        readonly property real reach: Phone.height * 0.3
        Glide { id: ask }
        Connections {
            target: IdleDimService
            function onScreenIsOffChanged() { if (IdleDimService.screenIsOff) { ask.hold(0); surface.password = ""; surface.errorText = "" } }
        }

        property string password: ""
        property bool checking: false
        property string errorText: ""
        readonly property bool ready: !surface.checking && sessionLock.waiting === 0

        PamContext {
            id: pam
            config: "system-auth"
            onResponseRequiredChanged: if (responseRequired && surface.checking) respond(surface.password)
            onCompleted: result => {
                surface.checking = false
                if (result === PamResult.Success) {
                    // The one and only unlock path.
                    surface.password = ""
                    sessionLock.fails = 0
                    sessionLock.release()
                } else {
                    sessionLock.failed()
                    surface.fail(result === PamResult.MaxTries ? "Too many attempts" : sessionLock.letters ? "Wrong password" : "Wrong PIN")
                }
            }
            onError: err => { surface.checking = false; surface.fail("Could not check it: " + PamError.toString(err)) }
        }
        function add(t) { if (surface.ready) { ask.run(1); surface.errorText = ""; surface.password += t } }
        function back() { if (surface.ready) surface.password = Array.from(surface.password).slice(0, -1).join("") }
        function tryAuth() {
            if (!surface.ready || surface.password.length === 0) return
            surface.errorText = ""
            surface.checking = true
            if (!pam.start()) { surface.checking = false; surface.fail("Could not start the check") }
        }
        function fail(msg) {
            surface.password = ""
            surface.errorText = msg
            shake.restart()
            if (typeof field.Accessible.announce === "function") field.Accessible.announce(msg)
        }

        Item {
            id: content
            anchors.fill: parent
            // A keyboard that is really there works too.
            focus: true
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) surface.tryAuth()
                else if (event.key === Qt.Key_Backspace) surface.back()
                else if (event.key === Qt.Key_Escape) surface.password = ""
                else if (event.text !== "" && event.text >= " " && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier))) surface.add(event.text)
                else return
                event.accepted = true
            }

            // The wallpaper out of focus: decoded a few dozen pixels wide and
            // stretched, which costs a phone nothing where a blur would.
            Image {
                anchors.fill: parent
                source: WallpaperService.currentWall !== "" ? "file://" + WallpaperService.currentWall : ""
                sourceSize: Qt.size(27, 60)
                fillMode: Image.PreserveAspectCrop
                smooth: true
                asynchronous: true
            }
            Rectangle { anchors.fill: parent; color: Theme.background; opacity: 0.55 }

            StatusRow { width: parent.width; showClock: false }

            // Under the pad, over the picture: the whole lock takes the swipe.
            DragHandler {
                target: null
                xAxis.enabled: false
                property real speed: 0
                property real from: 0
                onActiveTranslationChanged: {
                    if (!active) return
                    speed = -centroid.velocity.y / Phone.height
                    ask.hold(Math.max(0, Math.min(1, from - activeTranslation.y / surface.reach)))
                }
                onActiveChanged: {
                    if (active) { from = surface.asked; speed = 0; return }
                    ask.run(Gestures.panelRelease(surface.asked, speed, from > 0.5) ? 1 : 0, speed * Phone.height / surface.reach)
                }
            }

            Column {
                anchors { top: parent.top; topMargin: Phone.statusHeight + surface.theme.px(40); horizontalCenter: parent.horizontalCenter }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Time.clock(false, false); color: Theme.textPrimary
                    font.family: Theme.fontUi; font.pixelSize: surface.theme.fs(84); font.weight: Font.Medium; font.features: { "tnum": 1 }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Time.format("dddd, d MMMM"); color: Theme.textSecondary
                    font.family: Theme.fontUi; font.pixelSize: surface.theme.fs(17)
                }
            }

            // Which apps have something, and how much. What it says only where
            // Settings asks for that: a phone lies on tables.
            Column {
                id: waiting
                anchors { bottom: parent.bottom; bottomMargin: Phone.navHeight + surface.theme.px(72); left: parent.left; right: parent.right
                          leftMargin: Phone.edge; rightMargin: Phone.edge }
                spacing: surface.theme.px(8)
                opacity: 1 - surface.asked
                visible: opacity > 0
                readonly property var apps: {
                    const n = new Map()
                    if (SettingsService.lockNotifications === "none") return []
                    for (const x of NotificationService.list) {
                        const a = x.appName || "Notification"
                        if (n.has(a)) n.get(a).many += 1
                        else n.set(a, { name: a, many: 1, says: [x.summary, x.body].filter(t => t).join(": ") })
                    }
                    return Array.from(n.values()).slice(0, 5).reverse()          // the newest lowest
                }
                Repeater {
                    model: waiting.apps
                    Rectangle {
                        required property var modelData
                        width: waiting.width; height: surface.theme.px(52); radius: surface.theme.px(20)
                        color: Theme.surfaceRaised
                        Text {
                            anchors { left: parent.left; leftMargin: surface.theme.px(18); right: many.left; rightMargin: surface.theme.px(10); verticalCenter: parent.verticalCenter }
                            text: parent.modelData.name + (SettingsService.lockNotifications === "all" && parent.modelData.says ? "  " + parent.modelData.says : ""); textFormat: Text.PlainText; elide: Text.ElideRight
                            color: Theme.textPrimary; font.family: Theme.fontUi; font.pixelSize: surface.theme.fs(15); font.weight: Font.DemiBold
                        }
                        Text {
                            id: many
                            anchors { right: parent.right; rightMargin: surface.theme.px(18); verticalCenter: parent.verticalCenter }
                            text: parent.modelData.many === 1 ? "1 notification" : parent.modelData.many + " notifications"
                            color: Theme.textSecondary; font.family: Theme.fontUi; font.pixelSize: surface.theme.fs(13)
                        }
                    }
                }
            }
            // The words are a button too: not everyone can swipe.
            TouchButton {
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: Phone.navHeight + surface.theme.px(8) }
                opacity: 1 - surface.asked
                enabled: surface.asked < 0.5; visible: opacity > 0
                label: "Swipe up to unlock"; ink: Theme.textSecondary
                onTapped: ask.run(1)
            }

            Item {
                id: way
                width: parent.width; height: parent.height
                y: (1 - surface.asked) * surface.theme.px(80)
                opacity: surface.asked
                visible: opacity > 0
                enabled: surface.asked > 0.5
                Column {
                    id: entry
                    anchors { horizontalCenter: parent.horizontalCenter; horizontalCenterOffset: entry.off
                              bottom: sessionLock.letters ? keys.top : pad.top; bottomMargin: surface.theme.px(22) }
                    spacing: surface.theme.px(10)
                    property real off: 0
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: sessionLock.waiting > 0
                                  ? "Try again in " + (sessionLock.waiting >= 60 ? Math.ceil(sessionLock.waiting / 60) + " min" : sessionLock.waiting + " s")
                              : surface.errorText !== "" ? surface.errorText : surface.checking ? "Checking"
                              : sessionLock.letters ? "Enter your password" : "Enter your PIN"
                        color: sessionLock.waiting > 0 || surface.errorText !== "" ? Theme.danger : Theme.textPrimary
                        font.family: Theme.fontUi; font.pixelSize: surface.theme.fs(16)
                    }
                    Item {
                        id: field
                        width: Phone.width * 0.7; height: surface.theme.px(36)
                        Accessible.role: Accessible.EditableText
                        Accessible.passwordEdit: true
                        Accessible.name: sessionLock.letters ? "Password" : "PIN"
                        Accessible.description: surface.errorText
                        PasswordShapes {
                            anchors.fill: parent
                            length: surface.password.length
                            accent: Theme.active; text: Theme.text; background: Theme.background; danger: Theme.danger
                            error: surface.errorText !== ""; busy: surface.checking
                            speed: SettingsService.motionSpeed; motionScale: SettingsService.motionScale; reduced: SettingsService.reduceMotion
                            size: surface.theme.px(18)
                        }
                    }
                    SequentialAnimation {
                        id: shake
                        NumberAnimation { target: entry; property: "off"; to: Motion.travel(surface.theme.px(10)); duration: Motion.errorShake }
                        NumberAnimation { target: entry; property: "off"; to: -Motion.travel(surface.theme.px(8)); duration: Motion.errorShake }
                        NumberAnimation { target: entry; property: "off"; to: Motion.travel(surface.theme.px(4)); duration: Motion.errorShake }
                        NumberAnimation { target: entry; property: "off"; to: 0; duration: Motion.errorShake }
                    }
                }

                PinPad {
                    id: pad
                    visible: !sessionLock.letters
                    enabled: surface.ready
                    anchors { bottom: swap.top; bottomMargin: surface.theme.px(14); horizontalCenter: parent.horizontalCenter }
                    onTyped: t => surface.add(t)
                    onBackspace: surface.back()
                    onSubmit: surface.tryAuth()
                }
                KeyboardPane {
                    id: keys
                    visible: sessionLock.letters
                    enabled: surface.ready
                    anchors { bottom: swap.top; bottomMargin: surface.theme.px(6); left: parent.left; right: parent.right }
                    height: implicitHeight
                    onTyped: t => surface.add(t)
                    onKey: name => { if (name === "Return") surface.tryAuth(); else if (name === "BackSpace") surface.back() }
                }
                TouchButton {
                    id: swap
                    anchors { bottom: parent.bottom; bottomMargin: Phone.navHeight; horizontalCenter: parent.horizontalCenter }
                    label: sessionLock.letters ? "Use PIN pad" : "Use letters"; ink: Theme.textSecondary
                    onTapped: sessionLock.useLetters(!sessionLock.letters)
                }
            }
        }
    }
}
