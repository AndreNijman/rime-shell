//@ pragma AppId org.rimeos.Settings
import Quickshell
import Quickshell.Io
import QtQuick
import "./src/mobile"
import "./src/mobile/settings"
import "./src/services"
import "./src/"

// ─────────────────────────────────────────────────────────────────────────────
// shell-mobile.qml — Rime on a phone: home, quick settings, the app switcher,
// the on-screen keyboard and the lock screen, all by touch.
//
//     quickshell -p <this file>        (bin/rime-shell-mobile)
//
// A second entry point beside shell.qml, not a mode of it: neither loads the
// other's windows. The theme, the motion system and the services are the ones
// the desktop uses. Everything only the phone has is in src/mobile/.
// ─────────────────────────────────────────────────────────────────────────────
ShellRoot {
    id: shellRoot

    property var _i18n: null
    GuardLoader { id: guard }
    property bool _ready: false

    // The same start as shell.qml, for the same reasons (written there): the
    // lock first, then translations, then nothing that reads the settings until
    // a home directory from before the rename has been moved.
    Component.onCompleted: {
        LockKeeper.start()
        guard.start()
        // Out of the pocket it is the power key that wakes it.
        IdleDimService.patience = 4000
        WallpaperService.drawn = true

        const c = Qt.createComponent("./src/i18n/I18nBootstrap.qml")
        if (c.status === Component.Error)
            console.warn("Rime i18n: the Rime.I18n module did not load, so the shell stays in English —", c.errorString().trim())
        else
            _i18n = c.createObject(shellRoot)

        const f = Qt.createComponent("./src/mobile/FramesBootstrap.qml")
        if (f.status === Component.Error)
            console.info("rime-mobile: no Rime.Frames here, so what is under a finger is a frame later")

        if (migratedMarker.text() !== "") {
            _ready = true
        } else {
            migrateProc.running = true
            migrateTimeout.running = true
        }
    }

    FileView {
        id: migratedMarker
        path: Quickshell.env("HOME") + "/.config/rime-shell/.rime-shell-migrated"
        blockLoading: true
        printErrors: false
    }
    Process {
        id: migrateProc
        command: ["bash", Quickshell.shellDir + "/src/scripts/rime-shell-migrate.sh"]
        stdout: SplitParser { onRead: data => console.info(data) }
        stderr: SplitParser { onRead: data => console.warn(data) }
        onExited: { migrateTimeout.running = false; shellRoot._ready = true }
    }
    Timer {
        id: migrateTimeout
        interval: 2000
        onTriggered: {
            console.warn("rime-shell-migrate: still running after 2 s; starting the shell without waiting for it")
            shellRoot._ready = true
        }
    }

    // The lock is the first window. A shell that starts locked shows nothing else
    // until the compositor has covered the screen: not one frame of home before it.
    property bool _covered: false
    readonly property bool _mayShow: shellRoot._ready && (!LockState.locked || LockState.lockSecure)
    on_MayShowChanged: if (_mayShow) _covered = true

    LazyLoader {
        active: shellRoot._ready
        MobileLock {}
    }
    LazyLoader {
        active: shellRoot._covered

        Scope {
            // Singletons with work to do before anything asks them for it.
            property var _ipc:   MobileIpc
            property var _osk:   OskService
            property var _feel:  Haptics
            property var _idle:  IdleDimService
            property var _notes: NotificationService
            property var _ring:  RingLight
            property var _scale: PhoneScale
            property var _sleep: PhoneIdle
            property var _keys:  BackKeys
            property var _settings: PhoneSettings
            property var _watch: WatchNotes

            // The strips first: what maps later lies on top, and the stage and
            // the keyboard belong over them.
            MobileStatusBar {}
            MobileNavBar {}
            MobileBack {}
            MobileStage {}
            MobileKeyboard {}
            MobileNotch {}
            AlarmScreen {}
            LookWipe {}
            // The one ordinary window here, so the app id above is its own.
            SettingsWindow {}
        }
    }
}
