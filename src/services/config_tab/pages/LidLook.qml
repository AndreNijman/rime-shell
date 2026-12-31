import QtQuick
import "../../../"
import "../../"
import "../../../components/config"

// Closing the lid in the new look (SettingsLook). LidService says what the lid
// would do, from what, and how the last time went.
Column {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    width: parent ? parent.width : 0
    readonly property bool ok: LidService.available
    readonly property bool failed: LidService.checked && !root.ok
    readonly property var now: LidService.decision
    readonly property var last: LidService.report.period
    readonly property bool docked: LidService.logind.actsKnown && !LidService.logind.actsOnLid

    function said(t) {
        const s = String(t || "").trim()
        return s === "" ? "" : s.charAt(0).toUpperCase() + s.slice(1) + (/[.!?…]$/.test(s) ? "" : ".")
    }
    function degrees(c) { return Math.round(c) + " °C" }

    // Work, temperature, charge and VPN: a name, and what was measured.
    component Fact: CfgRow { statusTone: "dim"; plainText: true }

    CfgSection {
        title: ""
        StatusHero {
            art:  root.failed || root.now.id === "guard-suspend" ? "warn" : root.ok && root.now.id === "release" && !root.docked ? "moon" : "lid"
            tint: root.failed ? "warn" : root.now.id === "guard-suspend" ? "bad" : root.ok && (root.docked || root.now.id === "keep-working") ? "blue" : ""
            title: !LidService.checked ? "Checking…"
                 : root.failed ? "The lid setting could not be read"
                 : root.now.id === "guard-suspend" ? "The computer is about to sleep"
                 : root.docked ? "Closing the lid does nothing now"
                 : !LidService.logind.actsKnown ? "What the lid does could not be read"
                 : root.now.id === "keep-working" ? "Closing the lid keeps the computer awake now"
                 : root.now.id === "release" ? "Closing the lid puts the computer to sleep now" : LidService.headline
            detail: !LidService.checked ? "Looking at what is running."
                  : root.failed ? root.said(LidService.unavailableReason)
                  : root.now.id === "guard-suspend" ? root.said(root.now.guardLabel)
                  : root.docked ? (LidService.logind.externalDisplays > 0
                        ? "Another screen is connected, so the computer stays awake with the lid closed."
                        : "The system counts this computer as docked, so it stays awake with the lid closed.")
                  : LidService.pin === "on" ? "It stays awake whatever is running, until it gets too hot or the battery runs low."
                  : LidService.pin === "off" ? "Work that is still running stops."
                  : root.now.id === "keep-working" ? "Work is still running. When it ends, the computer sleeps."
                  : root.now.id === "release" ? "Nothing is running that keeps it awake." : root.said(root.now.why)
            CfgButton {
                label: LidService.busy ? "Checking…" : "Check again"
                art: "up"
                turning: LidService.busy
                enabled: !LidService.busy
                onClicked: LidService.refresh()
            }
        }
        CfgRow {
            label: "When the lid closes"
            description: "Whatever you choose, the computer sleeps before it gets too hot or runs out of battery."
            wide: true
            disabledReason: root.failed ? "Not available until the setting can be read." : ""
            CfgSegmented {
                options: [
                    { value: "auto", label: "Stay awake while work runs" },
                    { value: "on",   label: "Always stay awake" },
                    { value: "off",  label: "Always sleep" }
                ]
                value: LidService.pin
                enabled: root.ok && !LidService.busy
                onSelected: function (v) { LidService.setPin(v) }
            }
        }
        CfgRow {
            shown: LidService.policyNote !== ""
            art: "info"
            label: "Some settings files could not be opened"
            plainText: true
            description: LidService.policyNote + ". This is normal while another account is logged in. What is in force is shown above."
        }
    }

    CfgSection {
        title: "Right now"
        shown: root.ok
        Fact {
            label: "Lid"
            status: LidService.status.lid === "open" ? "Open" : LidService.status.lid === "closed" ? "Closed" : "Not known"
        }
        Fact {
            readonly property var it: LidService.work
            label: "Work running"
            description: "Agent sessions, counted again every time. A download or a copy does not count."
            status: it.kind === "sessions" ? (it.live === 0 ? "None" : it.live + (it.live === 1 ? " agent session" : " agent sessions")) : root.said(it.text)
            statusTone: it.tone === "danger" ? "bad" : "dim"
        }
        Fact {
            readonly property var it: LidService.thermal
            label: "Temperature"
            description: "The hottest part." + (it.criticalC !== null && it.criticalC !== undefined
                ? " The computer sleeps before it reaches " + root.degrees(it.criticalC) + ", the limit its maker set." : "")
            status: it.kind === "celsius" && it.celsius !== null ? root.degrees(it.celsius) : root.said(it.text)
            statusTone: it.tone === "danger" ? "bad" : "dim"
        }
        Fact {
            readonly property var it: LidService.charge
            readonly property int floor: LidService.status.batteryFloorPct
            visible: it.kind !== "no-battery"
            label: "Battery"
            description: floor > 0 ? "It sleeps at " + floor + "%, after saving what is running." : ""
            status: it.kind === "battery" && it.percent !== null ? it.percent + "%" : it.kind === "ac" ? "On mains power" : root.said(it.text)
            statusTone: it.tone === "danger" ? "bad" : "dim"
        }
        Fact {
            readonly property var it: LidService.vpn
            label: "VPN"
            description: "A connected VPN stays connected while the computer stays awake."
            status: it.state === "up" ? (it.name !== "" ? it.name + " is connected" : "Connected")
                  : it.state === "down" ? (it.name !== "" ? it.name + " lost its connection" : "Lost its connection")
                  : it.state === "none" ? "Not connected" : root.said(it.text)
            statusTone: it.tone === "danger" ? "bad" : "dim"
        }
        Fact {
            label: "Other screens"
            description: "With another screen connected, the lid does not put the computer to sleep."
            status: LidService.logind.externalDisplays > 0 ? LidService.logind.externalDisplays + " connected" : "None"
        }
        Fact {
            label: "Sleep on lid close"
            description: "What the system itself reports."
            status: LidService.logind.lidBlocked ? "Blocked" : "Not blocked"
        }
    }

    CfgSection {
        title: "Last time the lid was closed"
        shown: root.ok
        CfgRow {
            shown: !LidService.report.has
            art: LidService.checked && !LidService.report.ok ? "warn" : "lid"
            tone: LidService.checked && !LidService.report.ok ? "warn" : ""
            label: LidService.report.ok ? "Nothing recorded yet" : "The record could not be read"
            plainText: true
            description: LidService.report.ok ? "Close the lid once, and this shows how it went." : root.said(LidService.report.reason)
        }
        CfgRow {
            visible: LidService.report.has
            art: root.last.endedBy !== "" ? "warn" : "check"
            tone: root.last.endedBy !== "" ? "warn" : ""
            label: (root.last.stillClosed ? "Closed for " : "It was closed for ") + root.last.durationText
            description: root.last.closedAt > 0 ? "From " + Qt.formatDateTime(new Date(root.last.closedAt * 1000), "d MMMM, HH:mm")
                + (root.last.openedAt > 0 ? " to " + Qt.formatDateTime(new Date(root.last.openedAt * 1000), "HH:mm") : "") + "." : ""
        }
        Fact {
            visible: LidService.report.has
            label: "What was running"
            status: root.last.sessionsAtClose === 0 ? "Nothing" : root.last.sessionsAtClose + (root.last.sessionsAtClose === 1 ? " agent session" : " agent sessions")
        }
        Fact {
            visible: LidService.report.has
            label: "VPN"
            status: root.last.vpnHeld === true ? "Stayed connected" : root.last.vpnHeld === false ? "Lost its connection" : "Not in use"
            statusTone: root.last.vpnHeld === false ? "bad" : "dim"
        }
        Fact {
            visible: LidService.report.has
            label: "Battery used"
            status: root.last.chargeCost === null ? "Not recorded" : root.last.chargeCost > 0 ? root.last.chargeCost + "%" : "None"
        }
        Fact {
            visible: LidService.report.has && root.last.endedBy !== ""
            label: "Put to sleep by"
            description: "The guard that ended it."
            status: root.said(root.last.endedByLabel).replace(/\.$/, "")
            statusTone: "warn"
        }
        CfgRow {
            visible: LidService.report.has && root.last.poweredDown.length > 0
            label: "Turned off to save power"
            plainText: true
            description: root.said(root.last.poweredDown.join(", "))
        }
        CfgRow {
            visible: LidService.report.has && root.last.skipped.length > 0
            label: "Left on"
            plainText: true
            description: root.last.skipped.map(s => root.said(s.what + (s.why !== "" ? ": " + s.why : ""))).join(" ")
        }
    }
}
