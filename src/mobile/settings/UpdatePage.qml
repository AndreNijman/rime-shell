import QtQuick
import Quickshell
import Quickshell.Io
import "../"
import "../../"
import "../../components"
import "../../services"
import "../../services/liveupdate.js" as L
import "system.js" as Sys

// Reads what the updater wrote, as Settings → Updates does on the desktop, and
// hands the update itself to `sudo rime update` in a terminal.
Column {
    id: root
    readonly property ThemeSet theme: Phone.theme
    readonly property var hero: L.hero(UpdateStateService.status, UpdateStateService.checker)
    property bool hasRime: false
    property bool asked: false
    property string kernel: ""
    property string release: ""

    SetGroup {
        SetRow {
            tappable: false; tile: true
            glyph: root.hero.glyph; label: root.hero.title; detail: root.hero.detail.replace("This computer", "This phone")
            detailInk: root.hero.tone === "bad" ? Theme.danger : Theme.textSecondary
        }
        TouchButton {
            x: root.theme.px(18); width: parent.width - 2 * x
            visible: root.hasRime
            label: "Update in a terminal"; glyph: "󰚰"; fill: Theme.active; ink: Theme.onAccent
            onTapped: DesktopExec.runInTerminal(L.UPDATE_ARGV)
        }
        SetRow {
            visible: UpdateStateService.whatsNew !== null
            glyph: "󰖟"; label: "What's in this update"; arrow: true
            onTapped: ReleaseService.openUrl(UpdateStateService.whatsNew.url)
        }
        SetNote { visible: root.asked && !root.hasRime; text: "The rime command is not on this system, so it can't update itself yet." }
        SetNote { visible: root.hasRime; text: "It asks for your PIN or password. Keep the phone on a charger." }
    }
    SetGroup {
        title: "This phone"
        SetRow { tappable: false; glyph: "󰋽"; label: "Rime"; detail: UpdateStateService.bootedRelease || root.release || "Not known" }
        SetRow { tappable: false; glyph: "󰌽"; label: "Kernel"; detail: root.kernel || "Not known" }
    }
    SetGroup {
        title: "Storage"
        ServiceRef { service: DiskService; active: true }
        Repeater {
            model: DiskService.disks
            SetRow {
                required property var modelData
                tappable: false; glyph: "󰋊"
                label: modelData.mount ?? ""
                detail: modelData.usedStr + " used of " + modelData.totalStr + " (" + modelData.usedPct + "%)"
            }
        }
        SetNote { visible: DiskService.disks.length === 0; text: "Reading the storage" }
    }

    Ask { id: askRime; onAnswered: code => { root.hasRime = code !== 127; root.asked = true } }
    Ask { id: askKernel; onAnswered: (code, out) => root.kernel = out.trim() }
    Component.onCompleted: { askRime.ask(["rime", "--version"]); askKernel.ask(["uname", "-rm"]) }
    FileView {
        path: "/etc/os-release"; printErrors: false
        onLoaded: { const m = text().match(/^PRETTY_NAME="?([^"\n]*)/m); root.release = m ? m[1] : "" }
    }
}
