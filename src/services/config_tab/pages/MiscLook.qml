import QtQuick
import "../../../"
import "../../"
import "../../../components/config"

// Other settings in the new look (SettingsLook): what has no page of its own.
Column {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    width: parent ? parent.width : 0

    CfgSection {
        title: "Terminal"
        CfgRow {
            readonly property string trouble: TerminalService.error !== "" ? TerminalService.error : TerminalService.shadowed
            label: "Default terminal"
            plainText: true
            description: trouble !== "" ? trouble
                : TerminalService.busy ? "Changing it…"
                : TerminalService.resolvedId === "" ? "No terminal is installed that Rime can open."
                : "Opens for the shortcut, the desktop menu and commands the Shell runs for you. Its own settings stay as they are."
            CfgSegmented {
                objectName: "terminalChoice"
                options: TerminalService.options.map(function (t) {
                    return TerminalService.installed(t.key) ? { value: t.key, label: t.name }
                         : { value: t.key, label: t.name, dimmed: true, hint: t.name + " is not installed" }
                })
                value: TerminalService.requested !== "" ? TerminalService.requested : TerminalService.current
                enabled: !TerminalService.busy
                onSelected: function (v) { TerminalService.setDefault(v) }
            }
        }
    }

    CfgSection {
        title: "App search"
        CfgRow {
            label: "WolframAlpha key"
            description: WolframService.configured ? "Answers searches that start with a question mark."
                       : "Free at developer.wolframalpha.com. Without it, a question mark only does sums."
            CfgTextField {
                id: key
                property string draft: ""
                fieldWidth: root.theme.px(230)
                text: WolframService.appId
                placeholder: "XXXXXX-XXXXXXXXXX"
                onEdited:   function (t) { key.draft = t; later.restart() }
                onAccepted: function (t) { later.stop(); WolframService.setAppId(t) }
                Timer { id: later; interval: 700; onTriggered: WolframService.setAppId(key.draft) }
                // Leaving the page within that time still keeps what was typed.
                Component.onDestruction: if (later.running) WolframService.setAppId(key.draft)
            }
        }
    }

    CfgSection {
        title: "Session"
        CfgRow {
            readonly property string now: Compositor.modeName !== "" ? Compositor.modeName : "another one"
            label: "Window manager"
            wide: true
            description: Compositor.overrideIgnored
                ? "Set to " + Compositor.presentedName(Compositor.overrideName) + ", but this session is " + now + ", so it is ignored. Choose Automatic to clear it."
                : "Tells the Shell what it runs on. It does not switch to another one: you do that at the login screen."
            CfgSegmented {
                options: [{ value: "auto", label: "Automatic" }, { value: "hyprland", label: "Hyprland" },
                          { value: "niri", label: "niri" }, { value: "labwc", label: "labwc" }]
                value: Compositor.overrideName === "" ? "auto" : Compositor.overrideName
                onSelected: function (v) { Compositor.setOverride(v) }
            }
        }
        CfgRow {
            label: "In use"
            description: "Hyprland has every feature of the Shell. niri has its own overview. On labwc, the Shell cannot move windows between workspaces."
            status: Compositor.modeName === "" ? "Not one Rime supports"
                  : Compositor.modeName + (Compositor.overrideName === "" || Compositor.overrideIgnored ? ", found automatically" : ", chosen by you")
            statusTone: Compositor.modeName === "" ? "warn" : ""
        }
        CfgRow {
            visible: Compositor.isHyprland
            label: "Hyprland settings file"
            plainText: true
            readonly property string state_: ShellState.hyprConfig
            description: state_ === "ok" || state_ === "unknown" ? "hyprland.lua" : ShellState.hyprConfigFix
            status: ({ "ok": "Rime's part is loaded", "unknown": "Checking…", "no-config": "No hyprland.lua",
                       "not-lua": "Not a Lua file", "modules-missing": "Not loaded" })[state_] || state_
            statusTone: state_ === "ok" ? "ok" : state_ === "unknown" ? "dim" : "bad"
        }
        CfgRow {
            label: "Reload the Shell"
            description: "Bar and panels start again. Your windows stay."
            CfgButton { art: "up"; label: "Reload"; onClicked: LockKeeper.reload(true) }
        }
    }

    CfgSection {
        title: "Agents"
        CfgRow {
            resettable: typeof SettingsService.isDefault === "function" && !SettingsService.isDefault("agentsEnabled")
            onResetClicked: SettingsService.reset("agentsEnabled")
            label: "Agent features"
            description: "Shows coding agents in the dashboard, Settings, search and notifications."
            CfgSwitch {
                objectName: "agentFeaturesSwitch"
                checked: SettingsService.agentsEnabled
                onToggled: function (v) { SettingsService.set("agentsEnabled", v) }
            }
        }
    }

    CfgSection {
        title: "Resets"
        CfgRow {
            label: "Reset all shortcuts"
            description: "Every shortcut goes back to its default."
            CfgButton {
                variant: "danger"; label: "Reset"; confirm: "Reset them all?"
                onClicked: root.resetShortcuts()
            }
        }
        CfgRow {
            label: "Reset look and layout"
            description: "Every slider and switch goes back to its default, and the bar to the classic one. Shortcuts and wallpaper stay."
            CfgButton { variant: "danger"; label: "Reset"; confirm: "Reset it all?"; onClicked: SettingsService.resetAll() }
        }
    }
    signal resetShortcuts()
}
