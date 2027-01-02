import QtQuick
import "../../../"
import "../../"
import "../../../components/config"
import "../../liveupdate.js" as L

// Updates in the new look (SettingsLook). `page` is UpdatesPage: it reads the
// status files for both looks, and UpdateRunService runs the update.
Column {
    id: root
    width: parent ? parent.width : 0
    property var page: null
    readonly property var hero: root.page ? root.page.heroView : ({ kind: "unknown", title: "", detail: "" })
    readonly property string kind: root.hero.kind
    readonly property var parts: root.page ? root.page.components : []
    readonly property var doing: UpdateRunService.doing
    readonly property string afterword: root.page ? root.page.afterword : ""
    readonly property var notes: root.page ? root.page.whatsNew : null
    readonly property string advice: root.page && root.page.status.ok ? root.page.status.recommendation : ""

    readonly property var _said: ({
        "available":   { art: "down",    tint: "blue", title: "An update is ready", line: "It asks for your password and installs in the background. You can keep working." },
        "up-to-date":  { art: "check",   tint: "ok",   title: "Rime is up to date", line: root.hero.detail === root.afterword ? "" : "The last check found nothing newer." },
        "nothing":     { art: "check",   tint: "ok" },
        "asking":      { art: "lock",    tint: "" },
        "updating":    { art: root.doing.fetch === "done" ? "up" : "down", tint: "blue" },
        "unknown":     { art: "info",    tint: "",     title: "Not checked yet" },
        "applying":    { art: "up",      tint: "blue", title: "Installing the update…", line: "You can keep working." },
        "active":      { art: "check",   tint: "ok",   title: "The update is in use" },
        "restart":     { art: "restart", tint: "warn", title: "Restart to finish" },
        "deferred":    { art: "restart", tint: "warn" },
        "rolled-back": { art: "warn",    tint: "bad",  title: "The update was undone" },
        "failed":      { art: "warn",    tint: "bad",  title: "The update did not go in" }
    })[root.kind] || ({ art: "info", tint: "" })

    CfgSection {
        title: ""
        StatusHero {
            art:     root._said.art
            tint:    root._said.tint
            turning: root.kind === "applying"
            title:   root._said.title || root.hero.title
            detail:  root._said.line || root.hero.detail
            titleItem.textFormat:  Text.PlainText
            detailItem.textFormat: Text.PlainText
            CfgButton {
                visible: !["applying", "updating", "asking"].includes(root.kind)
                variant: root.kind === "available" ? "accent" : "default"
                label: root.kind === "failed" ? "Try again" : "Update now"
                onClicked: UpdateRunService.start()
            }
        }
        LookMeter {
            visible: root.doing.on
            label:   "Download"
            detail:  root.doing.amount
            value:   Math.max(0, root.doing.percent) / 100
            tone:    root.doing.fetch === "done" ? "ok" : "blue"
            status:  root.doing.fetch === "now" && root.doing.percent >= 0
                     ? [root.doing.more, root.doing.percent + "%"].filter(t => t !== "").join(", ")
                     : root.page ? root.page.partStatus(root.doing.fetch) : ""
        }
        CfgRow {
            shown: root.doing.on
            label: "Install"
            plainText: true
            status: root.page ? root.page.partStatus(root.doing.install) : ""
            statusTone: root.doing.install === "done" ? "ok" : root.doing.install === "now" ? "" : "dim"
        }
        CfgRow {
            shown: root.doing.on
            label: "Apps and device firmware"
            plainText: true
            status: root.page ? root.page.partStatus(root.doing.extras) : ""
            statusTone: root.doing.extras === "now" ? "" : "dim"
        }
        CfgRow {
            shown: root.afterword !== "" && root.afterword !== root.hero.detail
            label: "The last update"
            plainText: true
            description: root.afterword
        }
        CfgRow {
            shown: root.advice !== "" && root.advice !== root.hero.detail
            label: "What to do"
            description: SettingsLook.says(root.advice)
            plainText: true
        }
        CfgRow {
            label: "Running"
            plainText: true
            status: root.page && root.page.bootedRelease !== "" ? "Rime " + root.page.bootedRelease : "Not known"
        }
        CfgRow {
            shown: !!root.page && root.page.targetRelease !== "" && root.page.targetRelease !== root.page.bootedRelease
            label: "New version"
            plainText: true
            status: root.page ? "Rime " + root.page.targetRelease : ""
        }
        CfgRow {
            shown: root.notes !== null
            label: "What's in this update"
            plainText: true
            description: root.notes && root.notes.from !== "" ? "The release notes since " + root.notes.from + ", on rimeos.com."
                                                              : "The release notes, on rimeos.com."
            CfgButton { art: "link"; label: "Read"; onClicked: if (root.notes) ReleaseService.openUrl(root.notes.url) }
        }
        CfgRow {
            resettable: typeof SettingsService.isDefault === "function" && !SettingsService.isDefault("openReleaseNotes")
            onResetClicked: SettingsService.reset("openReleaseNotes")
            label: "Read the notes after each update"
            description: "Opens the page of the new release once."
            CfgSwitch {
                checked: SettingsService.openReleaseNotes
                onToggled: function (v) { SettingsService.set("openReleaseNotes", v) }
            }
        }
    }

    CfgSection {
        title: "What the update changed"
        shown: root.parts.length > 0
        Repeater {
            model: root.parts.length
            delegate: CfgRow {
                id: part
                required property int index
                readonly property var it: root.parts[part.index] || null
                readonly property var chip: L.chip(part.it ? part.it.state : "")
                plainText:   true
                label:       part.it ? part.it.label : ""
                description: L.componentLine(part.it).replace(" · ", " ")
                status:      part.it && part.it.state === "active" ? "In use now" : part.chip.text
                statusTone:  part.chip.tone === "neutral" ? "dim" : part.chip.tone
            }
        }
    }

    CfgSection {
        title: "In a terminal"
        CfgRow {
            label: "See the plan first"
            description: "What an update would change, without changing anything."
            CfgButton { art: "term"; label: "Show"; onClicked: DesktopExec.runInTerminal(L.PLAN_ARGV) }
        }
        CfgRow {
            label: "Explain the last update"
            description: "Why each part changed at once or waited for a restart."
            CfgButton { art: "term"; label: "Show"; onClicked: DesktopExec.runInTerminal(L.EXPLAIN_ARGV) }
        }
    }
}
