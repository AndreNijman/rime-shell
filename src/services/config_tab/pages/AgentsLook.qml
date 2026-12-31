import QtQuick
import "../../../"
import "../../"
import "../../../components/config"
import "../../agentpolicy.js" as Policy
import "../../agentstate.js" as AgentState

// Agents in the new look (SettingsLook), only with agent features on. `page`
// is AgentsPage, which works out the setting and the sessions for both looks.
Column {
    id: root
    width: parent ? parent.width : 0
    property var page: null
    readonly property bool on: AgentPolicyService.alwaysUnrestricted
    readonly property string refusal: AgentPolicyService.enableRefusal
    readonly property var live: root.page ? root.page._live : []

    CfgSection {
        title: "What a new session can reach"
        CfgRow {
            art: root.on ? "warn" : "lock"
            tone: root.on ? "bad" : ""
            label: "Always unrestricted agents"
            plainText: true
            description: AgentPolicyService.lastError !== "" ? AgentPolicyService.lastError
                : root.on ? "New sessions read and write any file you can. Turning this off counts at once and needs no password."
                : root.refusal !== "" ? "Cannot be turned on: " + root.refusal + ". Fix " + AgentPolicyService.configPath + " first."
                : "New sessions get the " + AgentPolicyService.defaultSandbox + " sandbox. Turning this on asks for your password on the desktop, not in the agent's terminal."
            CfgSwitch {
                readonly property bool blocked: AgentPolicyService.busy || (!root.on && root.refusal !== "")
                checked: root.on
                opacity: blocked ? 0.4 : 1
                Behavior on opacity { MotionFade {} }
                onToggled: function (v) { if (!blocked) AgentPolicyService.setAlwaysUnrestricted(v) }
            }
        }
        CfgRow {
            label: "Kept in"
            description: AgentPolicyService.configPath + ". It is read when a session starts, and stays after a restart."
            plainText: true
            status: AgentPolicyService.busy ? "Saving…" : AgentPolicyService.defaultSandbox
            statusTone: root.on ? "bad" : "dim"
        }
    }
    CfgSection {
        title: "What it does not change"
        CfgRow { label: "Administrator rights"; description: "sudo fails inside every session, whichever sandbox it has. System changes go through rime request, which a person approves." }
        CfgRow { label: "Passwords and keys"; description: "A session gets the result of an operation you allowed, never the key itself." }
        CfgRow { label: "The agent's own permission mode"; description: "A separate setting. This one does not change it." }
        CfgRow {
            art: "warn"
            tone: "warn"
            label: "What an unrestricted session can leave behind"
            description: "Start-up files of your terminal, a git hook or a service of your account. Those run as you the next time, without any of the session's limits."
        }
    }
    CfgSection {
        title: "Running now"
        CfgRow {
            visible: root.live.length === 0
            art: "term"
            label: "No sessions"
            description: AgentService.daemonUp ? "The setting above counts for the next one you start."
                                               : "The agent service is not running. Start it with rime agent enable in a terminal."
        }
        Repeater {
            model: root.live
            delegate: CfgRow {
                required property var modelData
                readonly property string mode: Policy.sessionSandbox(modelData)
                readonly property string own: Policy.sessionNative(modelData)
                art: "term"
                label: AgentState.agentName(modelData.agent) + " #" + modelData.id
                description: own !== "inherit" ? "Its own mode is " + own + "." : ""
                plainText: true
                status: mode
                statusTone: mode === "unrestricted" ? "bad" : "dim"
            }
        }
        CfgRow {
            visible: !!root.page && root.page._elsewhere.length > 0
            label: "Some sessions differ from the setting above"
            description: "A session keeps what it started with. Changing the setting does not move it."
        }
    }
}
