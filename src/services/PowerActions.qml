pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../"

// ─── PowerActions ────────────────────────────────────────────────────────────
// What a power menu offers and what each action runs: shut down, reboot, log
// out, lock, suspend, Gaming Mode and Windows. The classic power menu
// (PowerMenu.qml), its question (windows/ConfirmDialog.qml) and the new top
// bar's menu (bar/panels/MenuPanel.qml) all go through here, so there is one
// list, one pair of probes and one way to run each.
//
// A menu sets `wanted` when it is built; until then nothing is probed.
// ─────────────────────────────────────────────────────────────────────────────
Singleton {
    id: root

    readonly property var actions: [
        {
            label:   "Shut Down",
            icon:    "⏻",
            danger:  true,
            confirm: true,
            title:   "Shut Down?",
            message: "Your computer will power off. Save your work before continuing.",
            label2:  "Shut Down",
            action:  "shutdown"
        },
        {
            label:   "Reboot",
            icon:    "↺",
            danger:  true,
            confirm: true,
            title:   "Reboot?",
            message: "Your computer will restart. Save your work before continuing.",
            label2:  "Reboot",
            action:  "reboot"
        },
        {
            label:   "Windows",
            icon:    "󰖳",
            danger:  false,
            confirm: true,
            title:   "Boot into Windows?",
            message: "Your computer will restart into Windows. Save your work before continuing. It will boot back into Linux the next time.",
            label2:  "Restart to Windows",
            action:  "windows"
        },
        {
            label:   "Gaming",
            icon:    "󰊴",
            danger:  false,
            confirm: true,
            title:   "Switch to Gaming Mode?",
            message: "Your desktop closes and Steam Big Picture opens full screen, with nothing composited over the game and the machine at full power. Quitting Steam brings you straight back to the desktop. Save your work before continuing.",
            label2:  "Switch to Gaming Mode",
            action:  "gamingmode"
        },
        {
            label:   "Log Out",
            icon:    "󰍃",
            danger:  true,
            confirm: true,
            title:   "Log Out?",
            message: "You will be logged out of your session. Save your work before continuing.",
            label2:  "Log Out",
            action:  "logout"
        },
        {
            label:   "Lock",
            icon:    "󰌾",
            danger:  false,
            confirm: false,
            action:  "lock"
        },
        {
            label:   "Suspend",
            icon:    "⏾",
            danger:  false,
            confirm: false,
            action:  "suspend"
        },
    ]

    // Windows is offered ONLY when a bootable Windows actually exists.
    //
    // The button used to be shown unconditionally, which was misleading in two
    // different ways: on a Linux-only machine it advertised an OS that is not
    // there, and on a machine where Windows was removed but its EFI boot entry was
    // left behind (which is what Windows does when its partition is deleted) it
    // offered to reboot into a loader that no longer exists.
    //
    // The privileged helper answers that question properly — it resolves the boot
    // entry's ESP and confirms the Windows loader is present, rather than trusting
    // the entry's existence — so the decision is delegated to it via --check rather
    // than guessed at here. --check never touches NVRAM and never reboots.
    //
    // Failure closed: no helper, no sudoers rule, or a non-zero exit all leave this
    // false and the row simply absent. A shell running on a distro that ships no
    // helper therefore hides the button instead of showing a broken one.
    property bool windowsAvailable: false

    // Gaming Mode is offered ONLY on an image that actually ships it.
    //
    // Same posture as the Windows row, and for the same reason: this shell also
    // runs on the Daily edition and on non-Rime machines, where the gamescope
    // session does not exist. Advertising a button that logs you out and then
    // cannot start anything would be worse than not showing it.
    //
    // Both halves are required — the session file (so the greeter has something
    // to select) AND the switch helper (so the choice can be recorded). Failure
    // closed: anything unexpected leaves this false and the row absent.
    property bool gamingModeAvailable: false

    // windowsAvailable is read into a local FIRST, in the binding's own scope,
    // rather than only inside the filter callback. QML captures binding
    // dependencies by recording property reads during evaluation, and while the
    // callback does run synchronously here, keeping the read at this level makes
    // the dependency unambiguous — so the row appears the moment the probe
    // resolves, instead of the binding never re-evaluating.
    readonly property var visibleActions: {
        const showWindows = root.windowsAvailable
        const showGaming  = root.gamingModeAvailable
        return root.actions.filter(a =>
            (a.action !== "windows"     || showWindows) &&
            (a.action !== "gamingmode"  || showGaming))
    }

    // Probed once, when the first menu is built, rather than on every menu open:
    // --check mounts an ESP read-only to verify the loader, which is not something
    // to redo each time the menu is toggled.
    property bool wanted: false
    Process {
        id: windowsProbe
        running: root.wanted
        command: ["bash", Quickshell.shellDir + "/src/scripts/PowerControl.sh", "windows-check"]
        onExited: function(code) {
            root.windowsAvailable = (code === 0)
        }
    }

    // Probed once, like the Windows check. Cheap: two file tests and
    // a `command -v`.
    //
    // THE THIRD TEST IS THE ONE THAT WAS MISSING. This used to check the helper
    // and the session file only, never gamescope — but gamescope and Steam are
    // on-demand packages, not image content, so rime-gaming.desktop ships on
    // every machine while the binary it runs does not. The entry itself says so
    // and carries `TryExec=/usr/bin/gamescope` for exactly that reason, and
    // rime-greet's enumeration honours it.
    //
    // So the menu and the greeter disagreed. The menu offered "Gaming Mode" on
    // any Rime install; taking it logged the user out into a greeter that HID
    // the session, landing them back on the desktop with
    // `last-session=rime-gaming` recorded — which then selected by sort order
    // at the next login. The build gate in Containerfile.rime asserts the
    // greeter hides it; nothing asserted that this menu agrees.
    //
    // It reads TryExec out of the same file rather than naming gamescope here,
    // so the two surfaces cannot drift: change the entry and both follow.
    // Failure closed — an unreadable file, a missing helper or a TryExec that
    // resolves to nothing all leave the row absent.
    //
    // The paths come from RIME_SESSION_HELPER and RIME_SESSION_DIR when set,
    // which is the same pair PowerControl.sh already honours, so the gate can
    // be exercised against a fixture instead of against the machine running
    // the test.
    Process {
        id: gamingProbe
        running: root.wanted
        command: ["sh", "-c",
            "h=\"${RIME_SESSION_HELPER:-/usr/libexec/rime-session-select}\"; " +
            "d=\"${RIME_SESSION_DIR:-/usr/share/wayland-sessions}\"; " +
            "test -x \"$h\" || exit 1; " +
            "f=\"$d/rime-gaming.desktop\"; " +
            "test -f \"$f\" || exit 1; " +
            "t=$(sed -n 's/^TryExec=//p' \"$f\" | head -n1); " +
            "[ -z \"$t\" ] || command -v \"$t\" >/dev/null 2>&1"]
        onExited: function(code) {
            root.gamingModeAvailable = (code === 0)
        }
    }

    // Direct runner for non-confirm actions
    Process {
        id: runner
        property var pendingCmd: []
        command: pendingCmd
        onRunningChanged: if (!running) pendingCmd = []
    }

    function runDirect(action) {
        if (LockState.sealed && action !== "lock") return
        // Lock routes through shared state (engages windows/Lockscreen.qml
        // instantly) rather than spawning hyprlock. No external round-trip.
        if (action === "lock") {
            LockState.lock()
            Popups.archMenuOpen = false
            return
        }
        switch (action) {
            case "suspend": runner.pendingCmd = ["bash", Quickshell.shellDir + "/src/scripts/PowerControl.sh", "suspend"]; break
        }
        Popups.archMenuOpen = false
        // A machine that never wakes (a flat battery) keeps the notepad's last
        // edit: written first, for at most 200 ms, and suspend runs whatever
        // the notepad does.
        let ran = false
        const run = function () { if (ran) return; ran = true; runner.running = true }
        if (action !== "suspend") { run(); return }
        try { NotepadState.beforePower(run) }
        catch (e) { console.warn("PowerActions: the notepad was not written first: " + e); run() }
    }

    // An action whose question was answered with yes. Every one but lock can end
    // this shell with SIGTERM, which runs no QML: the notepad's last edit goes to
    // disk first, for at most 200 ms, and the action runs whatever the notepad does.
    Process {
        id: proc
        property var pendingCmd: []
        command: pendingCmd
    }
    function run(action) {
        if (LockState.sealed && action !== "lock") return
        proc.pendingCmd = ["bash", Quickshell.shellDir + "/src/scripts/PowerControl.sh", action]
        let ran = false
        const go = function () { if (ran) return; ran = true; proc.running = true }
        if (action === "lock") { go(); return }
        try { NotepadState.beforePower(go) }
        catch (e) { console.warn("PowerActions: the notepad was not written first: " + e); go() }
    }
}
