import Quickshell
import QtQuick
import "./src/components"
import "./src/services"
import "./src"

// The shell's keybinds on Hyprland reach it as global shortcuts, not as a
// `qs ipc call` process per press. Run by tests/run-hypr-global-shortcuts-test.sh.
//
// Checked against the shipped KeybindService and IpcManager:
//   - every untyped (IPC toggle) action is bound in the generated Lua as
//     hl.dsp.global("rime-shell:<action>") on its own combo, and no bind in the
//     file starts a `qs … ipc call … toggle` process;
//   - every one of those names has an IpcHandler with toggle() that
//     IpcManager.toggleTarget() reaches, so a shortcut press does what the IPC
//     call did (exercised for the launcher: the Dashboard opens on its Apps page
//     and closes again);
//   - an unknown name is refused rather than guessed at.
ShellRoot {
    id: root

    property int passed: 0
    property int failed: 0
    function check(name, cond) {
        if (cond) { root.passed++; console.log("  PASS  " + name) }
        else      { root.failed++; console.log("  FAIL  " + name) }
    }

    property Timer _wait: Timer {
        interval: 250
        repeat: true
        running: true
        property int tries: 0
        onTriggered: {
            tries++
            if (Object.keys(KeybindService.keybinds || {}).length > 0) { running = false; root.run() }
            else if (tries > 40) {
                running = false
                console.log("  FAIL  KeybindService never loaded its model")
                console.log("passed=" + root.passed + " failed=" + (root.failed + 1))
                Qt.exit(1)
            }
        }
    }

    function run() {
        const names = KeybindService.globalShortcutNames
        const lua = KeybindService._genLua()
        const binds = lua.split("\n").filter(function (l) { return l.indexOf("hl.bind(") === 0 })

        check("there are shell toggles to bind (" + names.length + ")", names.length >= 10)
        check("the launcher is one of them", names.indexOf("dashboard-launcher") >= 0)
        check("the app id is rime-shell", KeybindService.globalAppId === "rime-shell")

        // The harness runs on the defaults (no saved keybinds.json). A toggle
        // missing from the model, or with no key, is a failure here, not
        // something to skip, unless its default is deliberately unbound
        // (`key: ""` in _defaults, e.g. dashboard-agents): then it must get no
        // bind at all until the user gives it a key.
        const missing = []
        const unbound = []
        for (const n of names) {
            const kb = KeybindService.keybinds[n]
            const def = KeybindService._defaults[n]
            if (kb && !kb.key && def && def.key === "") {
                unbound.push(n)
                if (binds.some(function (l) { return l.indexOf('"rime-shell:' + n + '"') >= 0 }))
                    missing.push(n + " (unbound, but bound anyway)")
                continue
            }
            if (!kb || !kb.key) {
                missing.push(n + " (no key)")
                continue
            }
            const combo = kb.mods ? kb.mods + " + " + kb.key : kb.key
            const want = 'hl.bind("' + combo + '", hl.dsp.global("rime-shell:' + n + '"))'
            if (binds.indexOf(want) < 0)
                missing.push(n)
        }
        check("every toggle is bound as hl.dsp.global on its own combo, and an unbound default ("
              + unbound.join(", ") + ") on none"
              + (missing.length ? " (missing: " + missing.join(", ") + ")" : ""),
              missing.length === 0)
        check("most toggles have a default key (" + unbound.length + " of " + names.length + " unbound)",
              unbound.length * 4 < names.length)

        const spawning = binds.filter(function (l) { return l.indexOf(" ipc call ") >= 0 && l.indexOf(" toggle") >= 0 })
        check("no bind starts a qs ipc call toggle process"
              + (spawning.length ? " (" + spawning[0] + ")" : ""), spawning.length === 0)

        const globals = binds.filter(function (l) { return l.indexOf("hl.dsp.global(") >= 0 })
        const notToggles = globals.filter(function (l) {
            const m = l.match(/hl\.dsp\.global\("rime-shell:([^"]+)"\)/)
            return !m || names.indexOf(m[1]) < 0
        })
        check("every global bind names one of those toggles", globals.length > 0 && notToggles.length === 0)

        const noHandler = names.filter(function (n) { return IpcManager.ipcToggleHandler(n) === null })
        check("every toggle has an IpcHandler with toggle()"
              + (noHandler.length ? " (none for: " + noHandler.join(", ") + ")" : ""), noHandler.length === 0)

        check("an unknown shortcut name is refused", IpcManager.toggleTarget("rime-no-such-target") === false)

        // App launches post Hyprland's custom event rime-launch, then exec:
        // rime ui hypr-boost boosts the app's start-up on it.
        for (const k of ["app-terminal", "app-browser", "app-files"]) {
            const kb = KeybindService.keybinds[k]
            const combo = kb.mods + " + " + kb.key
            const line = binds.filter(function (l) { return l.indexOf('hl.bind("' + combo + '"') === 0 })[0] || ""
            check(k + " posts rime-launch before its exec",
                  /^hl\.bind\("[^"]+", function\(\) pcall\(function\(\) hl\.dispatch\(hl\.dsp\.event\("rime-launch"\)\) end\) hl\.dispatch\(hl\.dsp\.exec_cmd\("[^"]+"\)\) end\)$/.test(line))
        }
        check("other exec binds are left as they were",
              binds.filter(function (l) { return l.indexOf("rime-launch") >= 0 }).length === 3)
        check("off Hyprland, announcing a launch is a capability answer of false",
              CompositorService.announceLaunch() === false)

        Popups.dashboardOpen = false
        const opened = IpcManager.toggleTarget("dashboard-launcher")
        check("a launcher press opens the Dashboard on the Apps page",
              opened && Popups.dashboardOpen && Popups.dashboardPage === "launcher")
        IpcManager.toggleTarget("dashboard-launcher")
        check("a second press closes it", !Popups.dashboardOpen)

        console.log("passed=" + root.passed + " failed=" + root.failed)
        Qt.exit(root.failed === 0 ? 0 : 1)
    }
}
