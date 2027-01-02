import Quickshell
import Quickshell.Io
import QtQuick
import "./src/windows"
import "./src/popups"
import "./src/nexus"
import "./src/services"
import "./src/"

ShellRoot {
    id: shellRoot

    // ── Translations ─────────────────────────────────────────────────────
    // The QTranslator every qsTr() in this tree needs is installed by the
    // Rime.I18n QML module, whose plugin runs C++ while the import is being
    // resolved. src/i18n/I18nBootstrap.qml is the only file that names it, and
    // it is loaded through createComponent rather than imported here because a
    // failed import at THIS level is a desktop with no user interface — see
    // that file's header. A missing module leaves the shell in English and
    // says so by name.
    property var _i18n: null

    Component.onCompleted: {
        // Before anything else, and outside the gate below: a Shell that is a
        // reload or a restart of one that held the session lock locks again
        // now, while this generation is being created (services/system/
        // LockKeeper.qml). The lock screen itself is built behind the gate.
        LockKeeper.start();

        const c = Qt.createComponent("./src/i18n/I18nBootstrap.qml");
        if (c.status === Component.Error) {
            console.warn("Rime i18n: the Rime.I18n module did not load, so the shell stays in English —",
                         c.errorString().trim());
        } else {
            _i18n = c.createObject(shellRoot);
        }

        // The gate (below). Opened here, from completion, rather than by an
        // initial `_ready: true`: a LazyLoader that is active while its parent
        // is still being constructed builds the shell differently enough that
        // keyboard handling in the Dashboard broke (run-dashboard-keys-test,
        // 6 of 22 steps, every run), while one activated from here builds it
        // exactly as the direct children it used to be.
        if (migratedMarker.text() !== "") {
            _ready = true;
        } else {
            migrateProc.running = true;
            migrateTimeout.running = true;
        }
    }

    // ── Moving the user's data to its Rime names, before anything reads it ───
    // Everything below the gate reads or writes ~/.config/rime-shell and
    // ~/.cache/rime-shell, and several services create those directories when
    // they find nothing (the wallpaper service seeds and saves a default,
    // matugen's config is re-rendered at start). A machine coming from APEX
    // still has everything under the apex-shell names, so the first of those
    // writes would make the new directory exist, the migration would then
    // refuse to touch the old one, and the user would land on defaults with
    // their settings stranded next door. So nothing below is built until
    // src/scripts/rime-shell-migrate.sh has run: ordering by construction, not
    // by a race the migration usually wins.
    //
    // The script exits in milliseconds and always exits 0. The timer is the
    // bound on a home directory that hangs (a dead NFS mount): a desktop with
    // no bar is worse than one on defaults, so after two seconds the shell
    // starts anyway and says so.
    //
    // Once the script has found nothing left under the old names it leaves
    // ~/.config/rime-shell/.rime-shell-migrated, read synchronously at
    // completion: with it the gate opens there and then and the script does
    // not run, so every start after the one that migrated builds before
    // quickshell says the configuration loaded, as it did before the rename.
    FileView {
        id: migratedMarker
        path: Quickshell.env("HOME") + "/.config/rime-shell/.rime-shell-migrated"
        blockLoading: true
        printErrors: false
    }
    property bool _ready: false

    Process {
        id: migrateProc
        running: false
        command: ["bash", Quickshell.shellDir + "/src/scripts/rime-shell-migrate.sh"]
        stdout: SplitParser { onRead: data => console.info(data) }
        stderr: SplitParser { onRead: data => console.warn(data) }
        onExited: { migrateTimeout.running = false; shellRoot._ready = true; }
    }

    Timer {
        id: migrateTimeout
        interval: 2000
        running: false
        onTriggered: {
            if (shellRoot._ready) return;
            console.warn("rime-shell-migrate: still running after 2 s; starting the shell without waiting for it");
            shellRoot._ready = true;
        }
    }

    LazyLoader {
        active: shellRoot._ready

        Scope {
            // Force-instantiate lazy singletons that need startup behavior.
            //
            // Note what is deliberately NOT here: the telemetry services (Cpu, Mem,
            // Net, Disk, Gpu, CpuFreq, PowerProfile). They are refcounted and must stay
            // lazy — force-loading one would start its poll timer for the whole session,
            // which is the exact behaviour the perf work removed.
            property var _compositor: Compositor
            property var _niri:       NiriService
            property var _keybinds:   KeybindService
            // Shows what the booted release changed once after an update (it
            // decides on its own timer whether there is anything to show).
            // Here, not in the Variants below: one per screen would ask once
            // per monitor.
            property var _release:    ReleaseService
            // Fetches an update's notes as soon as it is known, where the
            // update did not bring them, so they are here when asked for.
            property var _notes:      ReleaseNotesService
            property var _ipc:        IpcManager

            // Must exist without anything referencing it: it is what raises the
            // low-battery warning, and nothing on screen "uses" it.
            property var _batteryAlert: BatteryAlert

            // Must exist for the same reason: it is what lets a phone's Do Not
            // Disturb reach this Shell, and nothing on screen "uses" it. Off
            // (no file read, no command) unless the person turned it on.
            property var _phoneFocus: PhoneFocusService

            // And for the same reason again: it is what sends a copy here to
            // the phones. Off (no watcher, no command) unless turned on.
            property var _phoneClipboard: PhoneClipboardService

            // And again: it is what announces a phone that starts using this
            // computer as a touchpad, whether or not a notch is on screen.
            property var _touchpad: TouchpadService

            // And again: a Shell started while the panel was dimmed for idle
            // puts the saved level back (IdleDimService). Nothing else runs
            // until hypridle calls it.
            property var _idleDim: IdleDimService

            // Must exist at startup for the same kind of reason: a display transaction
            // the previous shell left open has to be settled whether or not anybody
            // opens the Display page. Enumeration stays on demand — this costs one
            // `rime-display-guard.sh reconcile`, which exits immediately when there is
            // no transaction directory.
            property var _display: DisplayService

            Variants {
                model: Quickshell.screens

                delegate: Component {
                    Scope {
                        required property var modelData

                        // ── Windows ──────────────────────────────────────
                        // The classic bar or the new one (Settings → Appearance).
                        BarHost   { id: topBar;        screen: modelData }

                        Border    { id: leftBorder;    screen: modelData; edge: "left"   }
                        Border    { id: rightBorder;   screen: modelData; edge: "right"  }
                        Border    { id: bottomBorder;  screen: modelData; edge: "bottom" }

                        // ── Overlays ─────────────────────────────────────
                        // Dismisses all popups on click-outside or Escape
                        PopupDismiss { screen: modelData; screenName: modelData.name; topBar: topBar.bar }

                        // GPU mode change confirmation modal
                        ConfirmDialog { screen: modelData }

                        // ── All popups ───────────────────────────────────
                        // Add new popups in src/popups/PopupLayer.qml only
                        PopupLayer {
                            topBar:       topBar.bar
                            leftBorder:   leftBorder
                            rightBorder:  rightBorder
                            bottomBorder: bottomBorder
                        }

                        // Volume / brightness / mic level: in the centre notch now
                        // (TopBar); this capsule is the fallback where that notch cannot show it
                        Osd { screen: modelData }

                        // ALT+Tab. One per output, and only the one on the focused
                        // output draws; it takes no keyboard focus, so it cannot steal
                        // focus from the window it is about to activate.
                        WindowSwitcher { screen: modelData; screenName: modelData.name }

                        // Standalone settings window. Not part of PopupLayer on
                        // purpose: it is a window you leave open, so it must not be
                        // subject to the popup fleet's click-outside dismissal.
                        Nexus { screen: modelData; screenName: modelData.name; topBar: topBar.bar }

                        // Keep / Put it back, after a temporary display apply.
                        //
                        // Built for every output, like ConfirmDialog, because the apply
                        // it is asking about can destroy the output the settings window
                        // is on — which is why the question used to disappear instead of
                        // being asked (P0-018). Last in the delegate so it stacks above
                        // Nexus: both are Overlay surfaces, and a modal you cannot see
                        // is the bug, not the fix.
                        DisplayConfirm { screen: modelData; screenName: modelData.name }

                        // The keyboard shortcut sheet (SUPER+/), on the output it
                        // was asked for on, or the first when that one is gone.
                        // Built while open only.
                        LazyLoader {
                            active: {
                                if (!Popups.cheatSheetOpen && !Popups.cheatSheetMapped || Popups.barPanels.shortcuts) return false
                                const all = Quickshell.screens
                                for (let i = 0; i < all.length; i++)
                                    if (all[i].name === Popups.cheatSheetScreen)
                                        return all[i].name === modelData.name
                                return all.length > 0 && all[0].name === modelData.name
                            }
                            CheatSheet { screen: modelData }
                        }
                    }
                }
            }

            // The notepad. One window for the whole session, not one per
            // output: it moves to the focused output when it opens, and a
            // monitor arriving or leaving does not rebuild it (and lose its
            // undo history). Built on the first open, never at start.
            LazyLoader {
                active: NotepadState.built
                Notepad {}
            }

            // "What's in this update": one window for the session, built the
            // first time it is asked for.
            LazyLoader {
                active: ReleaseNotesService.built
                ReleaseNotes {}
            }

            // ── Native session lock ──────────────────────────────────
            // Top-level (NOT per-screen): WlSessionLock manages one surface per
            // output itself. Engages when LockState.locked is set.
            // Its first frame: the desktop as it was, taken just before the lock
            // engages (windows/LockCapture.qml).
            LockCapture {}
            Lockscreen {}
            // The unlock's exit over the live desktop (windows/UnlockCurtain.qml).
            UnlockCurtain {}
        }
    }
}
