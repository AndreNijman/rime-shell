import QtQuick
import "../../../"
import "../../"
import "../../../components/config"
import "../../../nexus"

// Recovery in the new look (SettingsLook). RecoveryService does all of it:
// checking only reads, and what needs an administrator is a command to copy.
Column {
    id: root
    width: parent ? parent.width : 0

    readonly property bool there: RecoveryService.available
    readonly property int  bad: RecoveryService.needsAttention
    function _plain(s) { return String(s || "").replace(/`/g, "") }
    function _cap(s)   { return SettingsLook.says(s) }

    CfgSection {
        title: ""
        StatusHero {
            art:  !RecoveryService.checked ? "life" : !root.there || root.bad > 0 ? "warn" : "check"
            tint: !RecoveryService.checked ? "" : !root.there || root.bad > 0 ? "warn" : "ok"
            title: !RecoveryService.checked ? "Checking this computer…"
                 : !root.there ? "Recovery is not available"
                 : root.bad === 0 ? "Nothing needs attention"
                 : root.bad + (root.bad === 1 ? " part needs attention" : " parts need attention")
            detail: !RecoveryService.checked || root.there ? "Checking only reads. Nothing changes until you press a button."
                                                           : "This version of Rime cannot check itself."
            CfgButton {
                art: "up"
                label: RecoveryService.busy ? "Checking…" : "Check again"
                turning: RecoveryService.busy
                enabled: !RecoveryService.busy
                onClicked: RecoveryService.refresh()
            }
        }
    }

    CfgSection {
        title: "Health"
        shown: root.there && RecoveryService.status.rows.length > 0
        Repeater {
            model: RecoveryService.status.rows.length
            delegate: CfgRow {
                required property int index
                readonly property var it: RecoveryService.status.rows[index] || null
                readonly property string state_: it ? it.state : ""
                label: !it ? "" : ({ "current-deployment": "The version in use", "previous-deployment": "The previous version" })[it.id] || it.label
                plainText: true
                description: it ? root._cap(it.detail) + (it.action !== "" ? (/[.!?]$/.test(it.detail) ? "" : ".") + " In a terminal: " + it.action : "") : ""
                status: state_ === "verified" ? "Healthy" : state_ === "available" ? "Not checked" : RecoveryService.stateLabel(state_)
                statusTone: RecoveryService.stateTone(state_) === "neutral" ? "dim" : RecoveryService.stateTone(state_)
            }
        }
    }

    CfgSection {
        title: "Repair"
        shown: root.there
        CfgRow {
            id: repair
            readonly property string phase: RecoveryService.repairPhase
            readonly property int here:  RecoveryService.repairHere.length
            readonly property int other: RecoveryService.repairSteps.length - repair.here
            readonly property bool ready: repair.phase === "checked" && repair.here > 0
            label: "Repair automatically"
            plainText: true
            description: repair.phase === "checking" ? "Looking for what can be fixed safely…"
                : repair.phase === "repairing" ? "Repairing…"
                : RecoveryService.repairMessage !== "" ? root._plain(RecoveryService.repairMessage)
                : repair.phase !== "checked" ? "Looks first and shows what it would do. It never removes anything."
                : repair.here + repair.other === 0 ? "Nothing to repair."
                : (repair.here > 0 ? repair.here + " can be fixed here" : "None can be fixed here")
                  + (repair.other > 0 ? ", " + repair.other + (repair.other === 1 ? " needs a terminal." : " need a terminal.") : ".")
            CfgButton {
                readonly property bool working: repair.phase === "checking" || repair.phase === "repairing"
                label: repair.phase === "checking" ? "Looking…" : repair.phase === "repairing" ? "Repairing…"
                     : repair.ready ? "Repair now" : "Look for problems"
                variant: repair.ready ? "accent" : "default"
                enabled: !working
                onClicked: repair.ready ? RecoveryService.runRepairs() : RecoveryService.checkRepairs()
            }
        }
        Repeater {
            model: RecoveryService.repairSteps.length
            delegate: CfgRow {
                id: step
                required property int index
                readonly property var it: RecoveryService.repairSteps[step.index] || null
                readonly property bool here: !!step.it && step.it.runnableHere
                art: step.here ? "check" : "term"
                label: step.it ? root._cap(step.it.what) : ""
                plainText: true
                description: step.it ? root._cap(step.it.whySafe) : ""
                LookCommand { visible: !step.here; command: RecoveryService.repairSystemCommand }
            }
        }
    }

    CfgSection {
        title: "Go back to the previous version"
        shown: root.there
        CfgRow {
            label: "Start the previous version again"
            plainText: true
            description: root._cap(RecoveryService.rollbackHint).replace(/([^.])$/, "$1.") + " Needs your password, so run it in a terminal."
            a11yExtra: "The command is: " + RecoveryService.rollbackCommand
            effect: "reboot"
            LookCommand { command: RecoveryService.rollbackCommand }
        }
        CfgRow {
            label: "Keep the current version"
            description: "Rime keeps two versions. Pin this one, and two bad updates in a row cannot push it out."
            a11yExtra: "The command is: " + RecoveryService.pinCommand
            LookCommand { command: RecoveryService.pinCommand }
        }
    }

    CfgSection {
        title: "Ways back in"
        note: "If the computer does not start as usual, these are your options."
        shown: root.there && RecoveryService.status.routes.length > 0
        Repeater {
            model: RecoveryService.status.routes.length
            delegate: CfgRow {
                required property int index
                readonly property var it: RecoveryService.status.routes[index] || null
                readonly property string mark: RecoveryService.routeMark(it ? it.available : null)
                label: !it ? "" : ({ "previous-deployment": "The previous version", "rescue-target": "Rescue mode",
                                     "boot-counting": "Going back by itself", "disposable-environment": "A throwaway system",
                                     "recovery-boot-entry": "A recovery entry in the start menu",
                                     "installer-media": "A Rime USB stick" })[it.id] || root._cap(it.id.replace(/-/g, " "))
                plainText: true
                description: it ? root._cap(it.how) : ""
                status: mark === "yes" ? "Available" : mark === "no" ? "Not available" : "Unknown"
                statusTone: mark === "yes" ? "ok" : "dim"
            }
        }
    }

    CfgSection {
        title: "Hardware check"
        shown: RecoveryService.doctor.ok
        LookMore {
            art: "tools"
            readonly property var all: RecoveryService.doctor.checks
            label: all.filter(c => c.ok).length + " of " + all.length + " checks passed"
            description: "A miss is not a fault. Not every computer has every part."
            Repeater {
                model: RecoveryService.doctor.checks.length
                delegate: CfgRow {
                    required property int index
                    readonly property var it: RecoveryService.doctor.checks[index] || null
                    label: it ? root._cap(it.check) : ""
                    plainText: true
                    status: it && it.ok ? "Found" : "Not found"
                    statusTone: it && it.ok ? "ok" : "dim"
                }
            }
        }
    }

    CfgSection {
        title: "Start over"
        shown: root.there
        LookMore {
            id: reset
            art: "restart"
            tone: "bad"
            label: "Reset Rime for this account"
            description: "Your documents, keys, apps and window manager settings stay."
            property string scope: "desktop"
            readonly property string phase: RecoveryService.resetPhase
            readonly property var plan: RecoveryService.plan
            readonly property bool listed: reset.phase === "planned" && reset.plan !== null
            readonly property string scopeSays: {
                for (const s of RecoveryService.status.resetScopes) if (s.id === reset.scope) return root._cap(s.summary)
                return ""
            }
            onToggled: function (open) { if (!open) RecoveryService.cancelReset(); reset.ack() }

            // The reset is only offered for the list that is on screen: the
            // service refuses one whose rows were not drawn here.
            function ack() {
                if (!reset.listed || !reset.open) { RecoveryService.revokeLossList(); return }
                RecoveryService.acknowledgeLossList(reset.plan.confirmToken, losses.count)
            }
            onListedChanged: reset.ack()
            onPlanChanged:   reset.ack()
            onPhaseChanged:  reset.ack()
            Component.onDestruction: RecoveryService.revokeLossList()

            CfgRow {
                label: "How much"
                description: reset.scopeSays
                plainText: true
                wide: true
                CfgSegmented {
                    enabled: reset.phase !== "committing"
                    options: [{ value: "desktop", label: "The Shell's settings" }, { value: "user", label: "Everything Rime keeps for you" }]
                    value: reset.scope
                    onSelected: function (v) { reset.scope = v; RecoveryService.cancelReset() }
                }
            }
            CfgRow {
                readonly property int n: reset.listed ? reset.plan.losses.length : 0
                label: reset.phase === "planning" ? "Looking…" : reset.phase === "committing" ? "Resetting…"
                     : reset.phase === "done" ? "Done"
                     : !reset.listed ? "See it first"
                     : n === 0 ? "Nothing to reset" : n + (n === 1 ? " thing will be reset" : " things will be reset")
                plainText: true
                description: reset.phase === "committing" ? "Copying first. Leave the computer alone until this is done."
                    : RecoveryService.resetMessage !== "" ? root._plain(RecoveryService.resetMessage)
                    : !reset.listed ? "Nothing is removed before you have seen the list."
                    : n === 0 ? "None of these files exist on this computer."
                    : "Everything except the cache is copied to a ~/rime-reset-backup folder first."
                CfgButton {
                    visible: !reset.listed
                    label: "Show what would go"
                    enabled: reset.phase !== "planning" && reset.phase !== "committing"
                    onClicked: RecoveryService.planReset(reset.scope)
                }
            }
            Repeater {
                id: losses
                model: reset.listed ? reset.plan.losses.length : 0
                onCountChanged: reset.ack()
                delegate: CfgRow {
                    required property int index
                    readonly property var it: reset.listed ? reset.plan.losses[index] : null
                    label: it ? root._cap(it.what) : ""
                    description: it ? "~/" + it.relative.replace(/^~?\//, "") + (it.disposition === "truncate" ? ", emptied and not removed" : "") : ""
                    plainText: true
                    status: it && it.backedUp ? "Copied first" : "Not copied"
                    statusTone: it && it.backedUp ? "dim" : "warn"
                }
            }
            CfgRow {
                visible: reset.listed && losses.count > 0
                label: "Stays as it is"
                plainText: true
                description: reset.listed ? root._cap(reset.plan.preserved.join(", ")) + "." : ""
                CfgButton {
                    variant: "danger"
                    label: losses.count === 1 ? "Reset 1 thing" : "Reset " + losses.count + " things"
                    confirm: "Click again to reset"
                    enabled: RecoveryService.commitReady
                    onClicked: if (RecoveryService.commitReady) RecoveryService.commitReset()
                }
            }
        }
    }

    CfgSection {
        title: "Looking for something else?"
        CfgRow {
            label: "Reset sliders and switches"
            description: "Removes nothing from the disk."
            CfgButton { label: "Other settings"; onClicked: NexusState.page = "misc" }
        }
        CfgRow {
            label: "Compare with how it should be"
            description: "That is the blueprint's job."
            CfgButton { label: "Blueprint"; onClicked: NexusState.page = "blueprint" }
        }
    }
}
