import QtQuick
import Quickshell
import Quickshell.Io
import "../src/components"
import "../src/services"

// ─────────────────────────────────────────────────────────────────────────────
// agent-service-idle-test.qml — AgentService runs `rime` only once the agent
// runtime has started in this session (its directory under XDG_RUNTIME_DIR
// exists).
//
// Driven by tests/run-agent-service-idle-test.sh, whose `rime` on PATH logs
// every call to $RIME_LOG and answers as the real CLI does: `[]` with the
// socket there, exit 1 without it. The socket is a real one, bound by a python
// process this test starts and stops. The service's own poll timer is
// shortened in place to 200 ms, so a few seconds cover many ticks.
//
//   off       agent features are off (the default, SettingsService.agentsEnabled)
//             and the runtime is up: no timer, no `rime`, though a page holds
//             the service; then they are turned on
//   none      no runtime directory, nothing holding the service: the service
//             reports the runtime down and checked, and runs no `rime` at all
//   viewed    a page holding it (ServiceRef): still none
//   up        the runtime starts (its directory and socket appear): both
//             commands run, and the runtime is up
//   down      the daemon stops (the socket goes, its directory stays, as it
//             does): the runtime reads as down, and the service keeps asking
//   again     so a daemon started again is seen
//   off again the features are turned off with it up: the list empties and
//             `rime` is not run again
//
// The runner runs it twice: with the harness's XDG_RUNTIME_DIR, and with it
// unset, where the service and the CLI both fall back to /run/user/<uid>.
// ─────────────────────────────────────────────────────────────────────────────

ShellRoot {
    id: root

    property int passed: 0
    property int failed: 0
    function check(name, cond, detail) {
        if (cond) { root.passed++; console.log("  PASS  " + name) }
        else      { root.failed++; console.log("  FAIL  " + name + (detail !== undefined ? " (" + detail + ")" : "")) }
    }

    // Where the CLI looks: $XDG_RUNTIME_DIR, or /run/user/<uid> without it.
    // The runner's second pass unsets it, inside a namespace whose /run/user
    // is its own tmpfs (and whose uid is 0), so the fallback is exercised
    // without going near the session's real runtime directory.
    readonly property string base: Quickshell.env("XDG_RUNTIME_DIR")
                                   || ("/run/user/" + Quickshell.env("EXPECT_UID"))
    readonly property string sock: base + "/rime-agentd/control.sock"

    FileView { id: rimeLog; path: Quickshell.env("RIME_LOG") || ""; blockLoading: true; blockAllReads: true; printErrors: false }
    function callsOf(re) {
        rimeLog.reload()
        return String(rimeLog.text()).split("\n").filter(l => re.test(l)).length
    }
    function calls() { return callsOf(/^rime (agent list|request pending)/) }

    // The runtime's socket, held open for as long as this runs.
    Process {
        id: listener
        command: ["python3", "-c",
            "import socket, sys, time\n" +
            "s = socket.socket(socket.AF_UNIX); s.bind(sys.argv[1]); s.listen()\n" +
            "time.sleep(60)", root.sock]
    }
    Process { id: mkdir; command: ["mkdir", "-p", root.sock.replace(/\/control\.sock$/, "")] }
    Process { id: rmdir; command: ["rm", "-rf", root.sock.replace(/\/control\.sock$/, "")] }
    Process { id: rmsock; command: ["rm", "-f", root.sock] }

    property bool viewing: false
    ServiceRef { service: AgentService; active: root.viewing }

    property int step: 0
    property int ticks: 0
    property int waited: 0
    property int mark: 0

    Timer {
        interval: 100; repeat: true; running: true
        onTriggered: {
            root.ticks++
            if (root.ticks > 400) { root.check("the test finished in time", false, "stuck at step " + root.step); root.finish(); return }
            switch (root.step) {
            case 0:
                root.check("the service looks for the runtime where the CLI does: " + root.base + "/rime-agentd",
                           AgentService._runtimeDir === root.base + "/rime-agentd", AgentService._runtimeDir)
                AgentService._timer.interval = 200
                root.check("agent features are off by default", SettingsService.agentsEnabled === false)
                root.viewing = true
                mkdir.running = true
                root.waited = 0
                root.step = 10
                break
            case 10:    // off: the runtime's directory is there and a page looks
                if (mkdir.running || ++root.waited < 20) break
                AgentService.refresh()
                root.check("off, the poll timer is stopped and no process runs",
                           AgentService.refCount === 1 && !AgentService._timer.running
                           && !AgentService._sessionProc.running && !AgentService._requestProc.running)
                root.waited = 0
                root.step = 11
                break
            case 11:
                if (++root.waited < 10) break
                root.check("off, no rime command was run", root.calls() === 0, root.calls() + " calls")
                root.viewing = false
                rmdir.running = true
                root.step = 12
                break
            case 12:
                if (rmdir.running) break
                SettingsService.set("agentsEnabled", true)
                root.waited = 0
                root.step = 1
                break
            case 1:     // none: twenty ticks with no runtime and nothing on screen
                if (++root.waited < 40) break
                root.check("with no runtime directory the service reports the runtime checked and down",
                           AgentService.everChecked === true && AgentService.daemonUp === false,
                           "everChecked=" + AgentService.everChecked + " daemonUp=" + AgentService.daemonUp)
                root.check("and has run no rime command", root.calls() === 0, root.calls() + " calls")
                root.viewing = true
                root.waited = 0
                root.step = 2
                break
            case 2:     // viewed: a page holds it, still no runtime
                if (++root.waited < 10) break
                root.check("with a page holding the service and no runtime, still no rime command",
                           AgentService.refCount === 1 && root.calls() === 0,
                           "refCount=" + AgentService.refCount + ", " + root.calls() + " calls")
                root.viewing = false
                mkdir.running = true
                root.step = 3
                break
            case 3:
                if (mkdir.running) break
                listener.running = true
                root.waited = 0
                root.step = 4
                break
            case 4:     // up: the runtime started
                if (!AgentService.daemonUp && ++root.waited < 40) break
                root.check("when the runtime starts, the service asks rime and sees it up",
                           AgentService.daemonUp === true, "daemonUp=" + AgentService.daemonUp)
                const lists = root.callsOf(/^rime agent list /), pend = root.callsOf(/^rime request pending /)
                root.check("both commands ran: rime agent list and rime request pending",
                           lists >= 1 && pend >= 1, lists + " agent list, " + pend + " request pending")
                listener.running = false
                rmsock.running = true
                root.waited = 0
                root.step = 5
                break
            case 5:     // down: the socket goes, the directory stays
                if (AgentService.daemonUp && ++root.waited < 40) break
                root.check("when the daemon stops, the runtime reads as down again", AgentService.daemonUp === false,
                           "daemonUp=" + AgentService.daemonUp)
                root.mark = root.calls()
                root.waited = 0
                root.step = 6
                break
            case 6:
                if (++root.waited < 10) break
                root.check("and the service keeps asking, as it always did after a stop",
                           root.calls() > root.mark, (root.calls() - root.mark) + " more calls")
                listener.running = true
                root.waited = 0
                root.step = 7
                break
            case 7:     // again: the daemon comes back
                if (!AgentService.daemonUp && ++root.waited < 40) break
                root.check("so a daemon started again is seen", AgentService.daemonUp === true,
                           "daemonUp=" + AgentService.daemonUp)
                SettingsService.set("agentsEnabled", false)
                root.check("turned off, the runtime and its sessions are no longer reported",
                           !AgentService.daemonUp && !AgentService.everChecked && AgentService.sessions.length === 0
                           && AgentService.requests.length === 0 && !AgentService._timer.running)
                root.waited = 0
                root.step = 13
                break
            case 13:
                // Half a second for a call already started to be logged.
                if (++root.waited < 5) break
                if (root.waited === 5) root.mark = root.calls()
                if (root.waited < 20) break
                root.check("and rime is not run again", root.calls() === root.mark, (root.calls() - root.mark) + " more calls")
                root.finish()
            }
        }
    }

    function finish() {
        root.step = 99
        listener.running = false
        console.log("passed=" + root.passed + " failed=" + root.failed)
        Qt.exit(root.failed === 0 ? 0 : 1)
    }
}
