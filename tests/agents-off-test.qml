import QtQuick
import Quickshell
import Quickshell.Io
import "./src/components"
import "./src/services"
import "./src/nexus"
import "./src"

// ─────────────────────────────────────────────────────────────────────────────
// agents-off-test.qml — the one switch for agent features
// (SettingsService.agentsEnabled), off by default, turned on, and turned off
// again in one running shell. Driven by tests/run-agents-off-test.sh, whose
// `rime` logs every call and has one running session, and whose agent runtime
// directory exists, so a service that polls at all is seen polling.
//
// The Dashboard and the settings window are tests/layout-test.qml's; the paired
// computers are tests/peer-agents-test.qml's.
// ─────────────────────────────────────────────────────────────────────────────
ShellRoot {
    id: root

    property int passed: 0
    property int failed: 0
    function check(name, cond, detail) {
        if (cond) { root.passed++; console.log("  PASS  " + name) }
        else      { root.failed++; console.log("  FAIL  " + name + (detail !== undefined ? " (" + detail + ")" : "")) }
    }

    FileView { id: rimeLog; path: Quickshell.env("RIME_LOG") || ""; blockLoading: true; blockAllReads: true; printErrors: false }
    function agentCalls() {
        rimeLog.reload()
        return String(rimeLog.text()).split("\n")
            .filter(l => /^rime (agent|request|host list|remote computers (agents|peek))/.test(l))
    }

    // Every agent service held the whole time, as a page on screen holds them.
    ServiceRef { service: AgentService; active: true }
    ServiceRef { service: RemoteAgentService; active: true }
    ServiceRef { service: PeerAgentService; active: true }
    ServiceRef { service: SearchService; active: true }

    function names()   { return SearchService.results.map(r => r.name) }
    function rowKeys() { return [].concat(...KeybindService.groupedActions.map(g => g.actions)) }

    function whenOff(stage) {
        const t = s => stage + ": " + s
        root.check(t("the poll timer is stopped and no agent process runs"),
                   !AgentService._timer.running && !AgentService._sessionProc.running && !AgentService._requestProc.running
                   && !RemoteAgentService._listProc.running && !RemoteAgentService._queryProc.running
                   && !RemoteAgentService._cooldown.running && !RemoteAgentService._advance.running
                   && !PeerAgentService.active && !PeerAgentService._queryProc.running && !PeerAgentService._cooldown.running)
        root.check(t("the session list is empty and not live"),
                   AgentService.sessions.length === 0 && AgentService.requests.length === 0 && !AgentService.daemonUp)

        const tabs = DashboardLayout.tabs.map(x => x.key), more = DashboardLayout.moreMenu.map(x => x.key)
        root.check(t("the Dashboard has no Agents page, in its tabs, its More menu or what is spoken"),
                   tabs.indexOf("agents") < 0 && more.indexOf("agents") < 0
                   && DashboardLayout.moreTab.spoken === "More: Tasks, Phone", DashboardLayout.moreTab.spoken)
        root.check(t("a request for it is answered with Home, and one for Tasks with Tasks"),
                   DashboardLayout.pageOr("agents") === "home" && DashboardLayout.pageOr("kanban") === "kanban")

        root.check(t("Settings has no Agents page, and the group is Privacy"),
                   !PageRegistry.has("agents") && PageRegistry.pageFor("privacy").group === "Privacy"
                   && PageRegistry.pageFor("firewall").group === "Privacy")

        const rows = root.names()
        root.check(t("searching \"claude\" finds the switch, no session and no hand-off"),
                   rows.indexOf("Agent features") >= 0
                   && !SearchService.results.some(r => r.kind === "agent" || r.payload === "agents"), JSON.stringify(rows))

        const keys = root.rowKeys()
        root.check(t("the unbound Dashboard: Agents shortcut is not listed; Push to Talk holds a key and is"),
                   keys.indexOf("dashboard-agents") < 0 && keys.indexOf("voice-ptt") >= 0)

        const off = IpcManager.agentsOff
        Popups.dashboardOpen = false
        const said = [IpcManager.dashboardAgents.toggle(), IpcManager.agentHelp.toggle(), IpcManager.agentHelp.open("start"),
                      IpcManager.agentHelp.state(), IpcManager.agentHelp.dismiss(), IpcManager.voicePtt.toggle(),
                      IpcManager.voicePtt.state()]
        root.check(t("every agent IPC target answers that agent features are off"),
                   off.indexOf("agent features are off") === 0 && said.every(x => x === off), JSON.stringify(said))
        root.check(t("and does nothing: no Dashboard, no guide, no microphone"),
                   !Popups.dashboardOpen && PushToTalkService.phase === "idle" && !PushToTalkService.micOpen)
        IpcManager.toggleTarget("dashboard-agents")
        root.check(t("nor does its keybind"), !Popups.dashboardOpen)
    }

    property int mark: 0
    // Each step runs once `until` (checked every 100 ms) holds, or after 10 s.
    property var steps: [
        { until: () => SettingsService._loaded && Object.keys(KeybindService.keybinds).length > 0, run: () => {
            root.check("agent features are off on a new setup", SettingsService.agentsEnabled === false)
            SearchService.query = "claude"
        } },
        { ticks: 30, run: () => {
            root.whenOff("off by default")
            AgentService.refresh(); AgentService._tick(); RemoteAgentService.refresh()
        } },
        { ticks: 10, run: () => {
            const c = root.agentCalls()
            root.check("off by default: no rime command was run for agents in four seconds, even when asked to refresh",
                       c.length === 0, c.join("; "))
            SettingsService.set("agentsEnabled", true)
        } },

        { until: () => AgentService.daemonUp && root.agentCalls().some(l => /^rime host list/.test(l)), run: () => {
            root.check("turned on, the services ask rime at once, with no restart",
                       AgentService.daemonUp && AgentService.sessions.length === 1 && AgentService._timer.running
                       && PeerAgentService.active && root.agentCalls().some(l => /^rime host list/.test(l)),
                       root.agentCalls().join("; "))
            root.check("the Dashboard's Agents page is back where it was",
                       DashboardLayout.tabs.map(x => x.key).join(" ") === "home stats agents kanban phone launcher"
                       && DashboardLayout.moreTab.spoken === "More: Agents, Tasks, Phone"
                       && DashboardLayout.pageOr("agents") === "agents")
            const ids = PageRegistry.pages.map(p => p.id)
            root.check("the Agents settings page is back after Firewall, in Privacy & agents",
                       ids[ids.indexOf("firewall") + 1] === "agents"
                       && PageRegistry.pageFor("privacy").group === "Privacy & agents")
            root.check("search has the session and the hand-off",
                       SearchService.results.some(r => r.kind === "agent")
                       && SearchService.results.some(r => r.kind === "command" && r.payload === "agents"), JSON.stringify(root.names()))
            root.check("the shortcut row is back", root.rowKeys().indexOf("dashboard-agents") >= 0)
            IpcManager.dashboardAgents.toggle()
            root.check("the IPC target opens the Agents page", Popups.dashboardOpen && Popups.dashboardPage === "agents")
            root.check("the guide opens", IpcManager.agentHelp.open("start") === "agent help open at start")
            IpcManager.agentHelp.close()

            // A microphone open when the switch goes off.
            PushToTalkService.sttCommand = "cat"
            PushToTalkService.pinnedTarget = String(AgentService.sessions[0].id)
            PushToTalkService.toggle()
            root.check("push to talk listens for the session", PushToTalkService.micOpen, PushToTalkService.lastError)
        } },
        { ticks: 5, run: () => SettingsService.set("agentsEnabled", false) },
        { ticks: 5, run: () => {
            root.check("turned off mid-sentence, the microphone closes and nothing is reported",
                       !PushToTalkService._recorder.running && PushToTalkService.phase === "idle", PushToTalkService.phase)
            // The Dashboard was left on Agents: its own key now closes it from Home.
            Popups.dashboardOpen = true
            IpcManager.dashboardHome.toggle()
            root.check("a Dashboard left on Agents counts as Home", !Popups.dashboardOpen)
            root.mark = root.agentCalls().length
        } },
        { ticks: 40, run: () => {
            root.whenOff("off again")
            const c = root.agentCalls().slice(root.mark)
            root.check("off again: no rime command for agents in four seconds", c.length === 0, c.join("; "))

            // A key the user gave the hidden shortcut is theirs.
            const kb = Object.assign({}, KeybindService.keybinds)
            kb["dashboard-agents"] = Object.assign({}, kb["dashboard-agents"], { mods: "SUPER", key: "F12" })
            KeybindService.keybinds = kb
            root.check("a key the user gave Dashboard: Agents keeps its row and its bind while off",
                       root.rowKeys().indexOf("dashboard-agents") >= 0
                       && KeybindService._genLua().indexOf('hl.bind("SUPER + F12", hl.dsp.global("rime-shell:dashboard-agents"))') >= 0)

            SettingsService.set("agentsEnabled", true)
            SettingsService.resetAll()
            root.check("resetting the settings turns them off", SettingsService.agentsEnabled === false)
        } }
    ]

    property int at: 0
    property int waited: 0
    Timer {
        interval: 100; repeat: true; running: true
        onTriggered: {
            if (root.at >= root.steps.length) {
                running = false
                console.log("passed=" + root.passed + " failed=" + root.failed)
                Qt.exit(root.failed === 0 ? 0 : 1)
                return
            }
            const s = root.steps[root.at]
            root.waited++
            if (s.until ? !s.until() && root.waited < 100 : root.waited < s.ticks) return
            root.waited = 0
            root.at++
            s.run()
        }
    }
}
