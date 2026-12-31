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
    property bool _said: false
    onSecureStateChanged: {
        LockedHintService.setLocked(sessionLock.secure || LockFileService.sticky)
        LockState.lockSecure = sessionLock.secure
        // Where a start of the phone ends, for the log: the compositor has shown
        // the lock on every screen, and it has the touch.
        if (sessionLock.secure && !sessionLock._said) { sessionLock._said = true; console.info("rime-mobile: the lock is on screen") }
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
            MobileState.padLeft = !sessionLock.letters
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

    // Its pictures, ready before it is: the surface is made anew for each lock,
    // and would show its plain colour until they were read.
    readonly property Image _photo: Image { source: PhoneLook.layer(""); sourceSize: Phone.pixels(Phone.width, Phone.height); fillMode: Image.PreserveAspectCrop; asynchronous: true }
    readonly property Image _tower: Image { source: PhoneLook.own ? PhoneLook.layer("front", ".png") : ""; asynchronous: true }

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
        color: PhoneLook.backdrop

        // 0 the clock and what has arrived, 1 the way in. A swipe up, or a tap.
        readonly property real asked: Math.max(0, Math.min(1, ask.value))
        readonly property real reach: surface.theme.px(300)
        Glide { id: ask; role: "release"; epsilon: 0.001 }
        // Locked with the screen on, it comes up out of black.
        readonly property real black: 1 - Math.max(0, Math.min(1, come.value))
        Glide { id: come; role: "homeBack"; epsilon: 0.002; value: 1; target: 1 }
        Component.onCompleted: if (!IdleDimService.screenIsOff) { come.hold(0); come.run(1) }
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
                    Haptics.play("wrong")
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
            Component.onCompleted: LockState.surfaceMade(content)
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

            Backdrop { anchors.fill: parent }

            StatusRow { width: parent.width; showClock: false; ink: PhoneLook.overPicture }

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
                    ask.run(Gestures.panelRelease(surface.asked, speed * Phone.height / surface.reach) ? 1 : 0, speed * Phone.height / surface.reach)
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                y: surface.theme.px(74) - 90 * surface.theme.scale * surface.asked
                opacity: front.opacity; visible: front.visible
                text: Time.format("dddd d MMMM")
                color: PhoneLook.overPicture; style: Text.Outline; styleColor: PhoneLook.wordEdge
                font.family: PhoneLook.font; font.pixelSize: surface.theme.fs(PhoneLook.text.heading); font.weight: Font.DemiBold; font.letterSpacing: -0.02 * surface.theme.fs(PhoneLook.text.heading)
            }
            BigClock { pin: surface.asked }
            // The tower stands before the clock while that is wide. It is the picture's
            // own, so it can go without anything seeming to.
            Image {
                visible: PhoneLook.own && opacity > 0
                opacity: Math.max(0, 1 - 3 * surface.asked)
                // Where it is in the picture, however the picture is cropped.
                readonly property real part: Math.max(Phone.width / 1080, Phone.height / 2400) * 1080 / 411
                x: Phone.width / 2 + (266.4 - 205.5) * part; y: Phone.height / 2 + (281.8 - 1200 * 411 / 1080) * part
                width: 144.6 * part; height: 213.3 * part
                source: PhoneLook.own ? PhoneLook.layer("front", ".png") : ""
                asynchronous: true
            }

            Item {
                id: front
                width: parent.width; height: parent.height
                y: surface.theme.scale * (60 * surface.black - 90 * surface.asked)
                opacity: Math.max(0, 1 - 2.2 * surface.asked)
                visible: opacity > 0
                enabled: surface.asked < 0.5

                // Which apps have something, and how much. What it says only where
                // Settings asks for that: a phone lies on tables.
                Column {
                    id: waiting
                    anchors { bottom: parent.bottom; bottomMargin: surface.theme.px(226); left: parent.left; right: parent.right
                              leftMargin: surface.theme.px(PhoneLook.edge); rightMargin: surface.theme.px(PhoneLook.edge) }
                    spacing: surface.theme.px(8)
                    readonly property bool open: SettingsService.lockNotifications === "all"
                    readonly property var apps: SettingsService.lockNotifications === "none" ? [] : MobileNotes.groups.slice(0, 5).reverse()    // the newest lowest
                    Repeater {
                        model: waiting.apps
                        Rectangle {
                            id: card
                            required property var modelData
                            readonly property var note: modelData.notes[0]
                            readonly property int many: modelData.notes.length
                            width: waiting.width; height: surface.theme.px(74); radius: surface.theme.px(PhoneLook.corner.note)
                            color: PhoneLook.lockNote
                            AppIcon {
                                id: icon
                                x: surface.theme.px(15); anchors.verticalCenter: parent.verticalCenter
                                width: surface.theme.px(44); height: width; ground: PhoneLook.dusk.off
                                entry: MobileNotes.entryFor(card.note); fallback: card.modelData.name
                            }
                            Column {
                                anchors { left: icon.right; leftMargin: surface.theme.px(12); right: parent.right; rightMargin: surface.theme.px(16); verticalCenter: parent.verticalCenter }
                                spacing: surface.theme.px(3)
                                Item {
                                    width: parent.width; height: title.height
                                    Text {
                                        id: title
                                        anchors { left: parent.left; right: when.left; rightMargin: surface.theme.px(10) }
                                        text: waiting.open && card.note.summary || card.modelData.name; textFormat: Text.PlainText; elide: Text.ElideRight
                                        color: PhoneLook.dusk.ink; font.family: PhoneLook.font; font.pixelSize: surface.theme.fs(PhoneLook.text.row); font.weight: Font.DemiBold
                                    }
                                    Text {
                                        id: when
                                        anchors { right: parent.right; baseline: title.baseline }
                                        text: MobileNotes.timeOf(card.note)
                                        color: PhoneLook.dusk.second; font.family: PhoneLook.font; font.pixelSize: surface.theme.fs(PhoneLook.text.label)
                                    }
                                }
                                Item {
                                    width: parent.width; height: says.height
                                    Text {
                                        id: says
                                        anchors { left: parent.left; right: more.left; rightMargin: surface.theme.px(10) }
                                        text: waiting.open ? MobileNotes.plain(card.note.body).replace(/\s+/g, " ") || card.modelData.name
                                                           : card.many === 1 ? "1 notification" : card.many + " notifications"
                                        textFormat: Text.PlainText; elide: Text.ElideRight
                                        color: PhoneLook.dusk.second; font.family: PhoneLook.font; font.pixelSize: surface.theme.fs(PhoneLook.text.small)
                                    }
                                    Text {
                                        id: more
                                        anchors { right: parent.right; baseline: says.baseline }
                                        text: waiting.open && card.many > 1 ? (card.many - 1) + " more" : ""
                                        color: PhoneLook.dusk.second; font.family: PhoneLook.font; font.pixelSize: surface.theme.fs(PhoneLook.text.label)
                                    }
                                }
                            }
                        }
                    }
                }
                // The torch, and the way in for someone who can't swipe.
                Rectangle {
                    x: surface.theme.px(PhoneLook.edge); width: parent.width - 2 * x; height: surface.theme.px(86); radius: height / 2
                    anchors { bottom: parent.bottom; bottomMargin: surface.theme.px(129) }
                    color: Torch.available ? PhoneLook.nav : "transparent"      // for one button there is no bar
                    TouchButton {
                        visible: Torch.available
                        anchors { left: parent.left; leftMargin: surface.theme.px(22); verticalCenter: parent.verticalCenter }
                        width: surface.theme.px(56); height: width
                        fill: Torch.on ? PhoneLook.navLit : "transparent"
                        name: Torch.on ? "Torch, on" : "Torch, off"
                        onTapped: Torch.toggle()
                        LineSign { anchors.centerIn: parent; width: surface.theme.px(26); height: width; name: "torch"; ink: Torch.on ? PhoneLook.navLitInk : PhoneLook.navInk }
                    }
                    TouchButton {
                        anchors.centerIn: parent
                        width: surface.theme.px(66); height: width
                        fill: PhoneLook.navLit; name: "Unlock"
                        onTapped: ask.run(1)
                        LineSign { anchors.centerIn: parent; width: surface.theme.px(30); height: width; name: "up"; ink: PhoneLook.navLitInk }
                    }
                }
            }

            Item {
                id: way
                width: parent.width; height: parent.height
                y: (1 - surface.asked) * surface.theme.px(150)
                opacity: Math.max(0, Math.min(1, 2 * surface.asked - 0.84))
                visible: opacity > 0
                enabled: surface.asked > 0.5
                Item {
                    id: entry
                    property real off: 0
                    x: entry.off; y: surface.theme.px(282)
                    width: parent.width
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: sessionLock.waiting > 0
                                  ? "Try again in " + (sessionLock.waiting >= 60 ? Math.ceil(sessionLock.waiting / 60) + " min" : sessionLock.waiting + " s")
                              : surface.errorText !== "" ? surface.errorText : surface.checking ? "Checking"
                              : sessionLock.letters ? "Enter your password" : "Enter your PIN"
                        color: PhoneLook.overPicture; style: Text.Outline; styleColor: PhoneLook.wordEdge
                        font.family: PhoneLook.font; font.pixelSize: surface.theme.fs(PhoneLook.text.heading); font.weight: Font.Medium; font.letterSpacing: -0.02 * surface.theme.fs(PhoneLook.text.heading)
                    }
                    // One shape for each that was typed, by its place alone. How many
                    // there should be is not known here, and not given away.
                    Item {
                        id: field
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: surface.theme.px(34); width: Phone.width * 0.7; height: surface.theme.px(32)
                        Accessible.role: Accessible.EditableText
                        Accessible.passwordEdit: true
                        Accessible.name: sessionLock.letters ? "Password" : "PIN"
                        Accessible.description: surface.errorText
                        PasswordShapes {
                            anchors.fill: parent
                            length: surface.password.length
                            accent: PhoneLook.overPicture; text: PhoneLook.overPicture; background: PhoneLook.nav; danger: PhoneLook.overPicture
                            error: surface.errorText !== ""; busy: surface.checking
                            speed: SettingsService.motionSpeed; motionScale: SettingsService.motionScale; reduced: SettingsService.reduceMotion
                            size: surface.theme.px(24); gap: surface.theme.px(10)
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
                    enabled: surface.ready; faint: sessionLock.waiting > 0
                    anchors { top: parent.top; topMargin: surface.theme.px(372); horizontalCenter: parent.horizontalCenter }
                    onTyped: t => surface.add(t)
                    onBackspace: surface.back()
                    onSubmit: surface.tryAuth()
                }
                // The keys stand on a ground of their own, as over an app.
                Rectangle {
                    visible: keys.visible
                    anchors { top: keys.top; topMargin: -surface.theme.px(12); left: parent.left; right: parent.right; bottom: parent.bottom }
                    color: PhoneLook.keyGround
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
                    anchors { bottom: parent.bottom; bottomMargin: surface.theme.px(38); horizontalCenter: parent.horizontalCenter }
                    label: sessionLock.letters ? "Use PIN pad" : "Use letters"; ink: sessionLock.letters ? PhoneLook.ink : PhoneLook.overPicture
                    onTapped: sessionLock.useLetters(!sessionLock.letters)
                }
            }

            // An alarm is stopped without unlocking, and over whatever else is here.
            AlarmCard {
                under: anchors.bottomMargin
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom
                          leftMargin: surface.theme.px(12); rightMargin: surface.theme.px(12); bottomMargin: Phone.navHeight + surface.theme.px(12) }
            }
        }
        // Off is black as well: where the output cannot be switched off (a screen
        // the bootloader set up), an OLED panel is dark all the same.
        Rectangle { anchors.fill: parent; color: "black"; visible: IdleDimService.screenIsOff || surface.black > 0; opacity: IdleDimService.screenIsOff ? 1 : surface.black }
        // Over everything and in nobody's way: a finger woke it, not the power key.
        Item { anchors.fill: parent; PointHandler { onActiveChanged: if (active) MobileIpc.notTheKey() } }
    }
}
