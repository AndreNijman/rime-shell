import QtQuick
import Quickshell
import Quickshell.Io
import "../../../"
import "../../"
import "../../../components"
import "../../../components/config"
import "../../../nexus"

// About in the new look (SettingsLook), in the Shell and in the app. `page` is
// AboutPage: it reads the release and opens the links for both looks.
Column {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    width: parent ? parent.width : 0
    property var page: null
    readonly property string release: root.page ? root.page.release : ""

    function _of(key) {
        for (const r of stats.rows) if (r.key === key) return r.value
        return ""
    }
    // The Shell's own version: a tag in a checkout, the packaged commit in an image.
    property string shellVersion: ""
    Process {
        running: true
        command: ["sh", "-c", 'git -C "$1" describe --tags --always 2>/dev/null || cut -c1-12 "$1/.rime-shell-commit" 2>/dev/null', "sh", Quickshell.shellDir]
        stdout: SplitParser { onRead: line => { if (line.trim() !== "") root.shellVersion = line.trim() } }
    }

    // Read while the page is looked at; the rows below draw it.
    Item {
        width: 0; height: 0; visible: false
        SystemStats { id: stats }
    }
    ServiceRef { service: stats; active: !!root.page && root.page.onScreen }

    CfgSection {
        title: ""
        Item {
            id: about
            readonly property string label: "About Rime"
            width: parent.width
            height: root.theme.px(92)
            RimeMark {
                id: mark
                objectName: "aboutRimeMark"
                x: root.theme.px(4)
                anchors.verticalCenter: parent.verticalCenter
                width: root.theme.px(58)
                height: Math.round(width * 36.194 / 44)
                accent: Theme.active
                foreground: Theme.active
                surface: SettingsLook.card
            }
            Column {
                anchors { left: mark.right; leftMargin: root.theme.px(20); right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: root.theme.px(1)
                Text {
                    text: "Rime OS"
                    font.family: Theme.fontUi
                    font.pixelSize: root.theme.fs(19)
                    font.weight: 650
                    color: Theme.textPrimary
                    Accessible.role: Accessible.StaticText
                    Accessible.name: text + " " + root.release
                }
                Text {
                    visible: text !== ""
                    text: root.release
                    textFormat: Text.PlainText
                    font.family: Theme.fontUi
                    font.pixelSize: root.theme.fs(13)
                    color: SettingsLook.dim
                }
            }
        }
    }

    CfgSection {
        title: "This computer"
        Repeater {
            model: [
                { k: "Name",        v: root._of("Hostname") },
                { k: "System",      v: root._of("Distro") },
                { k: "Shell",       v: root.shellVersion !== "" ? "Rime Shell " + root.shellVersion : "" },
                { k: "Session",     v: root._of("WM") },
                { k: "Kernel",      v: root._of("Kernel") !== "" ? "Linux " + root._of("Kernel") : "" },
                { k: "Packages",    v: root._of("Packages").replace(/\B(?=(\d{3})+$)/g, ",") },
                { k: "Running for", v: root._of("Uptime") }
            ]
            delegate: CfgRow {
                required property var modelData
                label: modelData.k
                plainText: true
                status: modelData.v !== "" ? modelData.v : stats.rows.length > 0 ? "Not known" : "…"
            }
        }
    }

    CfgSection {
        title: "Links"
        CfgRow {
            label: "Website"
            description: "rimeos.com"
            CfgButton { art: "link"; label: "Open"; onClicked: root.page.openUrl("https://rimeos.com") }
        }
        CfgRow {
            label: "Source code"
            description: "The Shell on GitHub"
            CfgButton { art: "link"; label: "Open"; onClicked: root.page.openUrl("https://github.com/AndreNijman/rime-shell") }
        }
        CfgRow {
            label: "Thanks to Brain_Shell"
            description: "Rime Shell grew out of it. By Brainitech, under the MIT licence."
            CfgButton { art: "link"; label: "Open"; onClicked: root.page.openUrl("https://github.com/Brainitech/Brain_Shell") }
        }
    }

    // In the Shell this is under Other settings, which the app does not have.
    CfgSection {
        visible: PageRegistry.appMode
        title: "Agents"
        CfgRow {
            resettable: typeof SettingsService.isDefault === "function" && !SettingsService.isDefault("agentsEnabled")
            onResetClicked: SettingsService.reset("agentsEnabled")
            label: "Agent features"
            description: "Shows the Agents page and the coding agent settings here."
            CfgSwitch {
                objectName: "agentFeaturesSwitch"
                checked: SettingsService.agentsEnabled
                onToggled: function (v) { SettingsService.set("agentsEnabled", v) }
            }
        }
    }
}
