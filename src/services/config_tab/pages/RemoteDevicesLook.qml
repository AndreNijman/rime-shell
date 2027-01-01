import QtQuick
import "../../../"
import "../../"
import "../../../components/config"
import "../../../nexus"

// Paired devices in the new look (SettingsLook): phones, then a card for each
// computer. The same two services and the same actions as the classic page.
Column {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    width: parent ? parent.width : 0

    readonly property bool failed: RemotePairingService.devicesError !== ""
    readonly property bool none: RemotePairingService.devicesChecked && RemotePairingService.devices.length === 0
    // The computer whose file is asked for by path (no file picker here).
    property string pathFor: ""

    function said(parts) {
        return parts.map(p => String(p || "").trim()).filter(p => p !== "")
            .map(p => p.charAt(0).toUpperCase() + p.slice(1) + (/[.!?…]$/.test(p) ? "" : ".")).join(" ")
    }

    CfgSection {
        title: "Phones and tablets"
        CfgRow {
            shown: !RemotePairingService.devicesChecked && !root.failed
            art: "phone"
            label: "Looking for paired devices…"
        }
        CfgRow {
            shown: root.failed || root.none
            art: root.failed ? "warn" : "phone"
            tone: root.failed ? "warn" : ""
            label: root.failed ? "The list could not be read" : "Nothing paired yet"
            plainText: true
            description: root.failed ? "The remote service did not answer. Paired devices still work." : "Show a code here and scan it with Rime Remote on your phone."
            CfgButton {
                label: root.failed ? "Try again" : "Pair a device"
                art: root.failed ? "up" : ""
                variant: root.failed ? "default" : "accent"
                onClicked: if (root.failed) RemotePairingService.refresh(); else NexusState.page = "remote-pair"
            }
        }
        CfgRow {
            shown: RemotePairingService.revokeError !== ""
            art: "warn"
            tone: "bad"
            label: "The device was not removed"
            plainText: true
            description: RemotePairingService.revokeError
        }
        Repeater {
            model: RemotePairingService.devices.length
            delegate: CfgRow {
                id: dev
                required property int index
                readonly property var it: RemotePairingService.devices[dev.index]
                    || ({ id: "", name: "", phone: null, lastSeenMs: null, revokedMs: 0, lastPath: "" })
                readonly property string now: RemotePairingService.deviceState(dev.it)
                readonly property bool told: RemotePairingService.actFor === dev.it.id && RemotePairingService.actText !== ""
                art: "phone"
                tone: dev.now === "connected" ? "on" : ""
                label: dev.it.name
                plainText: true
                description: dev.told ? RemotePairingService.actText
                    : dev.now === "revoked" ? "Removed. It has to scan a new code to come back."
                    : dev.now === "never" ? "Paired, but it has never connected."
                    : root.said([(dev.now === "connected" ? "Connected" : "Last seen " + RemotePairingService.lastSeen(dev.it))
                                 + (({ lan: dev.now === "connected" ? " over the local network" : " on the local network", relay: " through the relay" })[dev.it.lastPath] || ""), RemotePairingService.phoneLine(dev.it)])
                Row {
                    spacing: root.theme.px(8)
                    CfgButton {
                        visible: dev.now === "connected" && dev.it.phone !== null && dev.it.phone.canReceive
                        label: RemotePairingService.sending === dev.it.id ? "Sending…" : "Send clipboard"
                        art: "clip"
                        enabled: RemotePairingService.sending === ""
                        onClicked: RemotePairingService.sendClipboard(dev.it.id)
                    }
                    CfgButton {
                        visible: dev.now === "connected" && dev.it.phone !== null
                        label: RemotePairingService.ringing === dev.it.id ? "Ringing…" : "Ring"
                        art: "bell"
                        enabled: RemotePairingService.ringing === ""
                        onClicked: RemotePairingService.ring(dev.it.id)
                    }
                    CfgButton {
                        visible: dev.now !== "revoked"
                        label: RemotePairingService.revoking === dev.it.id ? "Removing…" : "Remove"
                        variant: "danger"
                        confirm: "Remove it?"
                        enabled: RemotePairingService.revoking === ""
                        onClicked: RemotePairingService.revoke(dev.it.id)
                    }
                }
            }
        }
        CfgRow {
            shown: RemotePairingService.verificationNote !== ""
            art: "lock"
            label: "Phone locks"
            plainText: true
            description: RemotePairingService.verificationNote
        }
    }

    CfgSection {
        title: "Computers"
        bare: true
        shown: ComputersService.computers.length > 0
        note: "Both computers decide: something goes across only when the other one takes it."
        Repeater {
            model: ComputersService.computerIds
            delegate: LookCard {
                id: comp
                required property string modelData
                readonly property string cid: comp.modelData
                readonly property var c: ComputersService.row(comp.cid)
                readonly property var st: ComputersService.stateOf(comp.c)
                readonly property bool live: comp.c.active
                readonly property bool busy: ComputersService.busyFor === comp.cid
                readonly property string note: ComputersService.sendingFor === comp.cid
                    ? "Sending " + ComputersService.sendingName + "…" : ComputersService.noteOf(comp.cid)

                component Share: CfgRow {
                    id: share
                    property string which: ""
                    property bool checked: false
                    visible: comp.live
                    plainText: true
                    disabledReason: comp.c.trusted ? "" : "Allow this computer first."
                    CfgSwitch {
                        checked: share.checked
                        enabled: ComputersService.busyFor === ""
                        onToggled: function (v) { ComputersService.setSwitch(comp.cid, share.which, v) }
                    }
                }

                LookMore {
                    art: "laptop"
                    tone: comp.st.token === "success" ? "on" : comp.st.token === "warning" ? "warn" : comp.st.token === "danger" ? "bad" : ""
                    label: comp.c.name
                    description: comp.note !== "" ? comp.note
                        : root.said([comp.st.word === "online" ? "Reachable now" : comp.st.word,
                                     comp.live && comp.st.word !== "online" ? ComputersService.reachedLine(comp.c) : "",
                                     comp.live ? ComputersService.presenceLine(comp.c) : "", ComputersService.introducedLine(comp.c)])

                    CfgRow {
                        shown: comp.c.needsAllow
                        label: "Allow this computer"
                        description: "It joined through another computer of yours. Allow it to share anything."
                        CfgButton {
                            label: comp.busy && ComputersService.busyKind === "allow" ? "Allowing…" : "Allow"
                            variant: "accent"
                            enabled: ComputersService.busyFor === ""
                            onClicked: ComputersService.allow(comp.cid)
                        }
                    }
                    Share {
                        which: "clipboard_send"; checked: comp.c.clipboardSend
                        label: "Send my clipboard to it"
                        description: SettingsService.phoneClipboard
                            ? "Text you copy here goes there, if it takes this computer's clipboard."
                            : "Nothing is sent while “Send my clipboard” is off, further down."
                    }
                    Share {
                        which: "clipboard_receive"; checked: comp.c.clipboardReceive
                        label: "Take its clipboard"
                        description: "Text copied there arrives here. Never while this screen is locked."
                    }
                    Share {
                        which: "files"; checked: comp.c.files
                        label: "Take its files"
                        description: "Saved in Downloads. Nothing is opened."
                    }
                    Share {
                        visible: comp.live && comp.c.handoff !== null
                        which: "handoff"; checked: comp.c.handoff === true
                        label: "Take its links"
                        description: "A link arrives as a notification. It opens when you press Open."
                    }
                    Share {
                        visible: comp.live && comp.c.health !== null && (WatchService.paired || comp.c.health)
                        which: "health"; checked: comp.c.health === true
                        label: "Share the watch readings"
                        description: "Steps, heart rate and sleep from the watch joined to this computer."
                    }
                    Share {
                        visible: comp.live && comp.c.earbuds !== null
                        which: "earbuds"; checked: comp.c.earbuds === true
                        label: "Share your earbuds"
                        description: "For earbuds paired with both. Using them on one pauses the other."
                    }

                    // Agents, only while they are on (Other settings).
                    CfgRow {
                        visible: comp.live && comp.c.agents !== null
                            && (SettingsService.agentsEnabled || comp.c.agents === "view" || comp.c.agents === "control")
                        label: "Its agents on this computer"
                        status: ComputersService.agentWord(comp.c.agents)
                        statusTone: "dim"
                        description: comp.c.agents === "control" ? "It can watch the agent sessions here, attach to them and type into them."
                            : comp.c.agents === "view" ? "It can see the agent sessions here and what they show. It cannot type into them."
                            : "It cannot see the agent sessions here."
                        CfgButton {
                            visible: comp.c.agents === "view" || comp.c.agents === "control"
                            label: comp.busy && ComputersService.busyKind === "agents" ? "Turning off…" : "Turn off"
                            variant: "danger"
                            enabled: ComputersService.busyFor === ""
                            onClicked: ComputersService.agentsOff(comp.cid)
                        }
                    }
                    Repeater {
                        model: SettingsService.agentsEnabled && comp.live && comp.c.agents !== null ? ComputersService.agentsLines(comp.c) : []
                        delegate: CfgRow {
                            required property var modelData
                            label: modelData.word
                            description: "Run this in a terminal here. It asks you to type the computer's name first."
                            LookCommand { command: modelData.line }
                        }
                    }
                    CfgRow {
                        visible: SettingsService.agentsEnabled && comp.live && comp.c.canAgents !== null
                        label: "Your agents on it"
                        status: ComputersService.agentWord(comp.c.canAgents)
                        statusTone: "dim"
                        description: (comp.c.canAgents === "control" ? "It says this computer can watch its agent sessions and work in them."
                            : comp.c.canAgents === "view" ? "It says this computer can watch its agent sessions."
                            : "It says this computer cannot see its agent sessions.")
                            + (comp.c.canAgentsMs !== null ? " Last heard " + ComputersService.agoText(comp.c.canAgentsMs) + "." : "")
                            + " Only someone at it can change this."
                    }

                    CfgRow {
                        visible: comp.live
                        label: "Send or remove"
                        description: "Removing it here removes this computer there too."
                        Row {
                            spacing: root.theme.px(8)
                            CfgButton {
                                visible: comp.c.trusted
                                label: "Send a file"
                                art: "file"
                                enabled: ComputersService.sendingFor === "" && ComputersService.pickingFor === ""
                                onClicked: {
                                    if (ComputersService.canPick) ComputersService.pickAndSend(comp.cid)
                                    else root.pathFor = root.pathFor === comp.cid ? "" : comp.cid
                                }
                            }
                            CfgButton {
                                label: comp.busy && ComputersService.busyKind === "remove" ? "Removing…" : "Remove"
                                variant: "danger"
                                confirm: "Remove it?"
                                enabled: ComputersService.busyFor === ""
                                onClicked: ComputersService.remove(comp.cid)
                            }
                        }
                    }
                    CfgRow {
                        shown: comp.live && root.pathFor === comp.cid
                        label: "File to send"
                        description: "Its full path."
                        Row {
                            spacing: root.theme.px(8)
                            CfgTextField {
                                id: path
                                fieldWidth: root.theme.px(320)
                                placeholder: "/home/you/Documents/file.pdf"
                                Accessible.name: "Path of the file to send to " + comp.c.name
                                onAccepted: send.press()
                            }
                            CfgButton {
                                id: send
                                label: "Send"
                                variant: "accent"
                                enabled: ComputersService.sendingFor === "" && path.text.trim() !== ""
                                onClicked: if (ComputersService.sendPath(comp.cid, path.text)) { path.text = ""; root.pathFor = "" }
                            }
                        }
                    }
                }
            }
        }
    }

    CfgSection {
        title: "Together with your phone"
        CfgRow {
            resettable: typeof SettingsService.isDefault === "function" && !SettingsService.isDefault("phoneFocus")
            onResetClicked: SettingsService.reset("phoneFocus")
            label: "Do not disturb follows your phone"
            description: "Turning it on or off on one does the same on the other. The phone needs Focus turned on in Rime Remote."
            CfgSwitch { checked: SettingsService.phoneFocus; onToggled: function (v) { SettingsService.set("phoneFocus", v) } }
        }
        CfgRow {
            resettable: typeof SettingsService.isDefault === "function" && !SettingsService.isDefault("phoneClipboard")
            onResetClicked: SettingsService.reset("phoneClipboard")
            label: "Send my clipboard"
            description: "Text you copy goes to your phone and to the computers you chose. Passwords, pictures and text over 64 KB are never sent."
            CfgSwitch { checked: SettingsService.phoneClipboard; onToggled: function (v) { SettingsService.set("phoneClipboard", v) } }
        }
    }

    CfgSection {
        title: "About removing"
        CfgRow { art: "x"; label: "It counts at once"; description: "An open connection is cut. The device stays in the list, marked as removed." }
        CfgRow { art: "qr"; label: "Coming back needs you"; description: "A removed device has to scan a new code, so someone has to be at this computer." }
    }
}
