import QtQuick
import "../../../"
import "../"
import "../../../components/config"

// Gaming in the new look (SettingsLook), from GamingService as in the classic
// look.
Column {
    id: root
    width: parent ? parent.width : 0
    readonly property bool usable: GamingService.available && GamingService.loaded
    readonly property bool absent: GamingService.loaded && !GamingService.available
    readonly property int partsHere: GamingService.setupChecks.concat(GamingService.otherChecks).filter(c => c.passed).length
    readonly property int parts: GamingService.setupChecks.length + GamingService.otherChecks.length

    CfgSection {
        title: ""
        shown: root.absent
        CfgRow {
            art: "game"
            label: "Not available here"
            plainText: true
            description: SettingsLook.says(GamingService.unavailableReason)
            CfgButton { art: "up"; label: "Try again"; onClicked: GamingService.refresh() }
        }
    }

    CfgSection {
        title: ""
        shown: !root.absent
        StatusHero {
            art: "game"
            tint: !root.usable ? "" : GamingService.ready ? "ok" : "warn"
            title: !root.usable ? "Checking…"
                 : GamingService.ready ? "Gaming Mode is ready"
                 : GamingService.missing.length === 1 ? "Gaming Mode needs one more thing installed"
                 : GamingService.missing.length > 1 ? "Gaming Mode needs " + GamingService.missing.length + " more things installed"
                 : "Gaming Mode is not ready yet"
            detail: "Your games full screen, with a controller. Quit Steam to come back to the desktop."
            CfgButton { art: "up"; label: "Check again"; enabled: GamingService.loaded; onClicked: GamingService.refresh() }
        }
        CfgRow {
            shown: root.usable && GamingService.preselected !== ""
            label: "Selected on the login screen"
            plainText: true
            status: ({ hyprland: "Hyprland", "rime-gaming": "Gaming Mode", gnome: "GNOME", plasma: "KDE Plasma", cosmic: "COSMIC" })[GamingService.preselected] || GamingService.preselected
        }
        CfgRow {
            shown: root.usable
            label: "Controllers"
            description: "Gaming Mode also works with a keyboard."
            status: GamingService.gamepads.length === 0 ? "None connected" : GamingService.gamepads.length + " connected"
            statusTone: GamingService.gamepads.length === 0 ? "dim" : ""
        }
    }

    CfgSection {
        title: "Not installed yet"
        shown: root.usable && GamingService.missing.length > 0
        Repeater {
            model: GamingService.missing
            delegate: CfgRow {
                required property var modelData
                label: modelData.label
                description: SettingsLook.says(modelData.why)
                status: "Missing"
                statusTone: "warn"
            }
        }
        CfgRow {
            label: "Install them"
            description: "Run this in a terminal. It asks for your password."
            LookCommand { command: GamingService.installLine }
        }
    }

    CfgSection {
        title: "Why it would not start"
        shown: root.usable && GamingService.blockers.length > 0
        Repeater {
            model: GamingService.blockers
            delegate: CfgRow { required property var modelData; art: "warn"; tone: "warn"; plainText: true; label: "Not ready"; description: SettingsLook.says(modelData) }
        }
    }

    CfgSection {
        title: "Speed while you play"
        shown: root.usable
        CfgRow {
            label: "Use"
            plainText: true
            description: GamingService.mode === "gaming" ? "Full power, with processor cores and graphics speed kept for the game."
                : GamingService.mode === "daily" ? "The computer decides for itself. Best when you are not playing."
                : GamingService.policyLine === "" ? "Reading the current mode…" : SettingsLook.says(GamingService.policyLine)
            CfgSegmented {
                options: [{ value: "daily", label: "Everyday" }, { value: "gaming", label: "Gaming" }]
                value: GamingService.mode
                enabled: !GamingService.switching
                onSelected: function (v) { GamingService.setMode(v) }
            }
        }
        CfgRow { art: "info"; label: "It stays where you put it"; description: "Rime does not switch this for you. Set it back to Everyday when you stop playing." }
        CfgRow {
            shown: GamingService.switchError !== ""
            art: "warn"; tone: "warn"
            label: "That did not work"
            plainText: true
            description: SettingsLook.says(GamingService.switchError)
        }
    }

    CfgSection {
        title: "On the desktop"
        CfgRow {
            label: "Leave games out of Alt Tab"
            description: "Alt Tab goes through everything else and never lands in a game. You can still open one any other way."
            CfgSwitch { checked: GamingService.hideFromSwitcher; onToggled: function (v) { GamingService.setHideFromSwitcher(v) } }
        }
        CfgRow {
            shown: root.usable
            label: "Show what you play on Discord"
            plainText: true
            description: GamingService.discordLine
            CfgSwitch {
                checked: GamingService.discordOn
                opacity: GamingService.discordBusy || !GamingService.discordOn && !GamingService.discordCanEnable ? 0.4 : 1
                onToggled: function (v) { GamingService.setDiscordPresence(v) }
            }
        }
        CfgRow {
            shown: root.usable && GamingService.discordError !== ""
            art: "warn"; tone: "warn"
            label: "That did not work"
            plainText: true
            description: SettingsLook.says(GamingService.discordError)
        }
    }

    CfgSection {
        title: "Worth knowing"
        shown: root.usable
        CfgRow { art: "desks"; label: "Games also run on the normal desktop"; description: "Gaming Mode is a choice, not a need." }
        Repeater {
            model: GamingService.warnings
            delegate: CfgRow { required property var modelData; art: "info"; plainText: true; label: "Note"; description: SettingsLook.says(modelData) }
        }
    }

    CfgSection {
        title: "Details"
        shown: root.usable && root.parts > 0
        LookMore {
            art: "tools"
            label: "How this computer is set up"
            description: root.partsHere + " of " + root.parts + " parts are present. They come with Rime."
            Repeater {
                model: GamingService.setupChecks.concat(GamingService.otherChecks)
                delegate: CfgRow {
                    required property var modelData
                    label: modelData.label || modelData.key
                    plainText: true
                    description: SettingsLook.says(modelData.source)
                    status: modelData.passed ? "Present" : "Missing"
                    statusTone: modelData.passed ? "ok" : "warn"
                }
            }
        }
    }
}
